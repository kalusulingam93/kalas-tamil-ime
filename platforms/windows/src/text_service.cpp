#include "text_service.h"

#include <cstdio>
#include <functional>
#include <new>
#include <utility>
#include <vector>

namespace {

/// All document access in TSF happens inside an edit session.
class EditSession final : public ITfEditSession {
public:
    using Body = std::function<void(TfEditCookie)>;

    /// Runs `body` now if the application allows it, otherwise as soon as it can.
    static bool Request(ITfContext* context, TfClientId client, Body body) {
        auto* session = new (std::nothrow) EditSession(std::move(body));
        if (!session) return false;
        HRESULT result = E_FAIL;
        HRESULT hr = context->RequestEditSession(client, session, TF_ES_SYNC | TF_ES_READWRITE, &result);
        if (hr == S_OK && result == TF_E_SYNCHRONOUS)
            hr = context->RequestEditSession(client, session, TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
        session->Release();
        return SUCCEEDED(hr) && SUCCEEDED(result);
    }

    STDMETHODIMP QueryInterface(REFIID iid, void** out) override {
        if (!out) return E_INVALIDARG;
        if (IsEqualIID(iid, IID_IUnknown) || IsEqualIID(iid, IID_ITfEditSession)) {
            *out = static_cast<ITfEditSession*>(this);
            AddRef();
            return S_OK;
        }
        *out = nullptr;
        return E_NOINTERFACE;
    }
    STDMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&refs_); }
    STDMETHODIMP_(ULONG) Release() override {
        LONG n = InterlockedDecrement(&refs_);
        if (n == 0) delete this;
        return n;
    }
    STDMETHODIMP DoEditSession(TfEditCookie cookie) override {
        body_(cookie);
        return S_OK;
    }

private:
    explicit EditSession(Body body) : body_(std::move(body)) {}
    ~EditSession() = default;
    LONG refs_ = 1;
    Body body_;
};

bool IsDown(int vk) { return (GetKeyState(vk) & 0x8000) != 0; }

bool IsModifier(WPARAM vk) {
    switch (vk) {
        case VK_SHIFT: case VK_LSHIFT: case VK_RSHIFT:
        case VK_CONTROL: case VK_LCONTROL: case VK_RCONTROL:
        case VK_MENU: case VK_LMENU: case VK_RMENU:
        case VK_LWIN: case VK_RWIN: case VK_CAPITAL: case VK_NUMLOCK: case VK_SCROLL:
            return true;
        default:
            return false;
    }
}

bool ReadFile(const std::wstring& path, std::vector<uint8_t>& bytes) {
    HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr);
    if (file == INVALID_HANDLE_VALUE) return false;
    LARGE_INTEGER size = {};
    bool ok = GetFileSizeEx(file, &size) && size.QuadPart > 0 && size.QuadPart < (1 << 20);
    if (ok) {
        bytes.resize(static_cast<size_t>(size.QuadPart));
        DWORD read = 0;
        ok = ::ReadFile(file, bytes.data(), static_cast<DWORD>(bytes.size()), &read, nullptr) && read == bytes.size();
    }
    CloseHandle(file);
    return ok;
}

void MoveCursorToEnd(TfEditCookie cookie, ITfContext* context, ITfRange* range) {
    ComPtr<ITfRange> end;
    if (FAILED(range->Clone(end.Put()))) return;
    end->Collapse(cookie, TF_ANCHOR_END);
    TF_SELECTION selection = {};
    selection.range = end.Get();
    selection.style.ase = TF_AE_NONE;
    selection.style.fInterimChar = FALSE;
    context->SetSelection(cookie, 1, &selection);
}

}  // namespace

TextService::TextService() { DllAddRef(); }

TextService::~TextService() {
    kte_engine_free(engine_);
    DllRelease();
}

STDMETHODIMP TextService::QueryInterface(REFIID iid, void** out) {
    if (!out) return E_INVALIDARG;
    if (IsEqualIID(iid, IID_IUnknown) || IsEqualIID(iid, IID_ITfTextInputProcessor) ||
        IsEqualIID(iid, IID_ITfTextInputProcessorEx)) {
        *out = static_cast<ITfTextInputProcessorEx*>(this);
    } else if (IsEqualIID(iid, IID_ITfThreadMgrEventSink)) {
        *out = static_cast<ITfThreadMgrEventSink*>(this);
    } else if (IsEqualIID(iid, IID_ITfKeyEventSink)) {
        *out = static_cast<ITfKeyEventSink*>(this);
    } else if (IsEqualIID(iid, IID_ITfCompositionSink)) {
        *out = static_cast<ITfCompositionSink*>(this);
    } else {
        *out = nullptr;
        return E_NOINTERFACE;
    }
    AddRef();
    return S_OK;
}

STDMETHODIMP_(ULONG) TextService::AddRef() { return InterlockedIncrement(&refs_); }

STDMETHODIMP_(ULONG) TextService::Release() {
    LONG n = InterlockedDecrement(&refs_);
    if (n == 0) delete this;
    return n;
}

HRESULT TextService::NotEaten(BOOL* eaten) {
    if (!eaten) return E_INVALIDARG;
    *eaten = FALSE;
    return S_OK;
}

// ---- activation -----------------------------------------------------------

STDMETHODIMP TextService::Activate(ITfThreadMgr* threadMgr, TfClientId clientId) {
    return ActivateEx(threadMgr, clientId, 0);
}

STDMETHODIMP TextService::ActivateEx(ITfThreadMgr* threadMgr, TfClientId clientId, DWORD) {
    if (!threadMgr) return E_INVALIDARG;
    threadMgr_ = ComPtr<ITfThreadMgr>(threadMgr);
    clientId_ = clientId;
    if (!engine_) LoadEngine();

    ComPtr<ITfSource> source;
    HRESULT hr = threadMgr->QueryInterface(IID_ITfSource, source.PutVoid());
    if (SUCCEEDED(hr))
        hr = source->AdviseSink(IID_ITfThreadMgrEventSink, static_cast<ITfThreadMgrEventSink*>(this), &threadMgrCookie_);

    ComPtr<ITfKeystrokeMgr> keys;
    if (SUCCEEDED(hr)) hr = threadMgr->QueryInterface(IID_ITfKeystrokeMgr, keys.PutVoid());
    if (SUCCEEDED(hr)) hr = keys->AdviseKeyEventSink(clientId, static_cast<ITfKeyEventSink*>(this), TRUE);

    if (FAILED(hr)) Deactivate();
    return hr;
}

STDMETHODIMP TextService::Deactivate() {
    Flush();
    if (threadMgr_) {
        ComPtr<ITfKeystrokeMgr> keys;
        if (SUCCEEDED(threadMgr_->QueryInterface(IID_ITfKeystrokeMgr, keys.PutVoid())))
            keys->UnadviseKeyEventSink(clientId_);
        ComPtr<ITfSource> source;
        if (threadMgrCookie_ != TF_INVALID_COOKIE &&
            SUCCEEDED(threadMgr_->QueryInterface(IID_ITfSource, source.PutVoid())))
            source->UnadviseSink(threadMgrCookie_);
    }
    threadMgrCookie_ = TF_INVALID_COOKIE;
    composition_.Reset();
    compositionContext_.Reset();
    threadMgr_.Reset();
    clientId_ = TF_CLIENTID_NULL;
    kte_reset(engine_);
    return S_OK;
}

void TextService::LoadEngine() {
    std::vector<uint8_t> json;
    char error[256] = "cannot read the layout file";
    if (ReadFile(ModuleDirectory() + kLayoutFile, json))
        engine_ = kte_engine_new(json.data(), json.size(), error, sizeof error);
    if (!engine_) {
        // Without a layout every key passes through, so the user can still type.
        OutputDebugStringA("Kalas_Tamil (OT): ");
        OutputDebugStringA(error);
        OutputDebugStringA("\n");
    }
}

STDMETHODIMP TextService::OnSetFocus(ITfDocumentMgr*, ITfDocumentMgr*) {
    Flush();
    kte_reset(engine_);
    return S_OK;
}

// ---- keys -----------------------------------------------------------------

bool TextService::IsKeyboardDisabled(ITfContext* context) const {
    ComPtr<ITfCompartmentMgr> manager;
    if (FAILED(context->QueryInterface(IID_ITfCompartmentMgr, manager.PutVoid()))) return false;
    for (const GUID* id : {&GUID_COMPARTMENT_KEYBOARD_DISABLED, &GUID_COMPARTMENT_EMPTYCONTEXT}) {
        ComPtr<ITfCompartment> compartment;
        VARIANT value;
        VariantInit(&value);
        if (SUCCEEDED(manager->GetCompartment(*id, compartment.Put())) &&
            compartment->GetValue(&value) == S_OK && value.vt == VT_I4 && value.lVal != 0)
            return true;
    }
    return false;
}

bool TextService::IsEmulated(ITfContext* context) {
    TF_STATUS status = {};
    return SUCCEEDED(context->GetStatus(&status)) && (status.dwStaticFlags & TF_SS_TRANSITORY);
}

bool TextService::SystemTypes(WPARAM vk, UINT scan, uint32_t ch) {
    BYTE state[256] = {};
    if (!GetKeyboardState(state)) return true;
    WCHAR text[8] = {};
    // Flag 4 leaves the keyboard's dead-key state alone (Windows 10 1607).
    const int length = ToUnicodeEx(static_cast<UINT>(vk), scan, state, text, ARRAYSIZE(text), 4, GetKeyboardLayout(0));
    return length == 1 && text[0] == ch;
}

bool TextService::IsEaten(Action action) {
    return action == Action::Type || action == Action::Backspace || action == Action::FlushAndResend;
}

TextService::Key TextService::Classify(ITfContext* context, WPARAM vk, LPARAM info) const {
    if (!engine_ || !context || IsModifier(vk) || IsKeyboardDisabled(context)) return {};

    const bool composing = kte_is_composing(engine_) != 0;
    // Emulated contexts receive finished text as messages, after the key that
    // finished it: letting the key through would put a space before the word.
    const bool emulated = composing && IsEmulated(context);
    const Key pass{!composing ? Action::Pass : emulated ? Action::FlushAndResend : Action::PassAndFlush, 0};
    if (IsDown(VK_CONTROL) || IsDown(VK_MENU) || IsDown(VK_LWIN) || IsDown(VK_RWIN)) return pass;
    if (vk == VK_BACK) return composing ? Key{Action::Backspace, 0} : pass;

    if (vk == VK_SPACE) return emulated ? Key{Action::Type, ' '} : pass;

    // Physical position, not the character: the Latin layout in use is irrelevant.
    UINT scan = (info >> 16) & 0xFF;
    const bool extended = (info & (1 << 24)) != 0;
    if (scan == 0 && vk != VK_PACKET) scan = MapVirtualKeyW(static_cast<UINT>(vk), MAPVK_VK_TO_VSC);
    if (scan == 0 || extended) return pass;
    const uint32_t ch = kte_physical_char(engine_, scan, IsDown(VK_SHIFT), GetKeyState(VK_CAPITAL) & 1);
    if (ch == 0) return pass;
    // Keys the layout leaves alone may pass only if Windows would type the same
    // character. Its own Tamil keyboard is active underneath and has other
    // characters on Shift + the number row.
    if (!emulated && !kte_would_consume(engine_, ch) && SystemTypes(vk, scan, ch)) return pass;
    return {Action::Type, ch};
}

STDMETHODIMP TextService::OnTestKeyDown(ITfContext* context, WPARAM vk, LPARAM info, BOOL* eaten) {
    if (!eaten) return E_INVALIDARG;
    const Key key = Classify(context, vk, info);
    *eaten = IsEaten(key.action);
    // The application acts on the key itself, so finish our text before it does
    // (Enter in Excel, Tab in a dialog, Ctrl+S in Word).
    if (key.action == Action::PassAndFlush) Flush();
    return S_OK;
}

STDMETHODIMP TextService::OnKeyDown(ITfContext* context, WPARAM vk, LPARAM info, BOOL* eaten) {
    if (!eaten) return E_INVALIDARG;
    const Key key = Classify(context, vk, info);
    *eaten = FALSE;
    if (key.action == Action::PassAndFlush) Flush();
    if (key.action == Action::FlushAndResend) {
        // Nothing is being composed when it comes back, so it passes through.
        Flush();
        INPUT input = {};
        input.type = INPUT_KEYBOARD;
        input.ki.wVk = static_cast<WORD>(vk);
        input.ki.wScan = static_cast<WORD>((info >> 16) & 0xFF);
        input.ki.dwFlags = (info & (1 << 24)) ? KEYEVENTF_EXTENDEDKEY : 0;
        *eaten = SendInput(1, &input, sizeof input) == 1;
        return S_OK;
    }
    if (!IsEaten(key.action)) return S_OK;

    ComPtr<TextService> self(this);
    ComPtr<ITfContext> target(context);
    *eaten = EditSession::Request(context, clientId_, [self, target, key](TfEditCookie cookie) {
        KteOutput out = {};
        if (key.action == Action::Backspace) {
            kte_backspace(self->engine_, &out);
        } else {
            if (!kte_is_composing(self->engine_))
                kte_set_context(self->engine_, self->CharacterBeforeCursor(cookie, target.Get()));
            kte_process(self->engine_, key.ch, &out);
            // Not a key of the layout, and passing it on would type it too late or wrong.
            if (!out.consumed && out.commit_len < KTE_COMMIT_CAP) out.commit[out.commit_len++] = static_cast<uint16_t>(key.ch);
        }
        self->Apply(cookie, target.Get(), out);
    });
    return S_OK;
}

// ---- document -------------------------------------------------------------

void TextService::Flush() {
    if (!kte_is_composing(engine_)) return;
    // Settle the state now: the application may only grant the edit session
    // later, when this service is already serving another document.
    KteOutput out = {};
    kte_flush(engine_, &out);
    ComPtr<ITfComposition> ending = std::move(composition_);
    ComPtr<ITfContext> target = std::move(compositionContext_);
    if (!target) return;

    ComPtr<TextService> self(this);
    EditSession::Request(target.Get(), clientId_, [self, target, ending, out](TfEditCookie cookie) {
        if (!ending) {
            self->Apply(cookie, target.Get(), out);
            return;
        }
        // The syllable is already on screen as composing text, so ending the
        // composition commits it. Only a lone prefix sign has to be erased.
        ComPtr<ITfRange> range;
        if (out.commit_len == 0 && SUCCEEDED(ending->GetRange(range.Put())))
            range->SetText(cookie, 0, nullptr, 0);
        ending->EndComposition(cookie);
    });
}

void TextService::Apply(TfEditCookie cookie, ITfContext* context, const KteOutput& out) {
    if (out.commit_len > 0) {
        if (composition_ || StartComposition(cookie, context)) {
            SetCompositionText(cookie, out.commit, out.commit_len);
            EndComposition(cookie);
        } else {
            // The application refuses compositions; insert the finished text.
            ComPtr<ITfInsertAtSelection> insert;
            ComPtr<ITfRange> range;
            if (SUCCEEDED(context->QueryInterface(IID_ITfInsertAtSelection, insert.PutVoid())) &&
                SUCCEEDED(insert->InsertTextAtSelection(cookie, 0, reinterpret_cast<const WCHAR*>(out.commit),
                                                        static_cast<LONG>(out.commit_len), range.Put())) && range)
                MoveCursorToEnd(cookie, context, range.Get());
        }
    }
    if (out.preedit_len > 0) {
        if (composition_ || StartComposition(cookie, context))
            SetCompositionText(cookie, out.preedit, out.preedit_len);
        else
            compositionContext_ = ComPtr<ITfContext>(context);  // Flush still needs a target.
    } else if (composition_) {
        // Backspaced to nothing, or a lone prefix sign was dropped.
        SetCompositionText(cookie, nullptr, 0);
        EndComposition(cookie);
    } else {
        compositionContext_.Reset();
    }
}

int32_t TextService::CharacterBeforeCursor(TfEditCookie cookie, ITfContext* context) const {
    TF_SELECTION selection = {};
    ULONG fetched = 0;
    if (FAILED(context->GetSelection(cookie, TF_DEFAULT_SELECTION, 1, &selection, &fetched)) || fetched == 0)
        return KTE_CONTEXT_UNKNOWN;
    ComPtr<ITfRange> range;
    *range.Put() = selection.range;  // GetSelection already added a reference.

    LONG shifted = 0;
    if (FAILED(range->Collapse(cookie, TF_ANCHOR_START)) ||
        FAILED(range->ShiftStart(cookie, -1, &shifted, nullptr)))
        return KTE_CONTEXT_UNKNOWN;
    WCHAR ch = 0;
    ULONG length = 0;
    if (SUCCEEDED(range->GetText(cookie, 0, &ch, 1, &length)) && length == 1) return ch;

    // Nothing there: the start of the text, unless this is one of the emulated
    // contexts that never expose their document.
    return IsEmulated(context) ? KTE_CONTEXT_UNKNOWN : KTE_CONTEXT_START;
}

bool TextService::StartComposition(TfEditCookie cookie, ITfContext* context) {
    ComPtr<ITfInsertAtSelection> insert;
    ComPtr<ITfContextComposition> starter;
    ComPtr<ITfRange> range;
    if (FAILED(context->QueryInterface(IID_ITfInsertAtSelection, insert.PutVoid())) ||
        FAILED(context->QueryInterface(IID_ITfContextComposition, starter.PutVoid())) ||
        FAILED(insert->InsertTextAtSelection(cookie, TF_IAS_QUERYONLY, nullptr, 0, range.Put())) || !range)
        return false;
    // Succeeds with no composition when the application declines.
    if (FAILED(starter->StartComposition(cookie, range.Get(), static_cast<ITfCompositionSink*>(this), composition_.Put())) ||
        !composition_)
        return false;
    compositionContext_ = ComPtr<ITfContext>(context);
    return true;
}

void TextService::SetCompositionText(TfEditCookie cookie, const uint16_t* text, uint32_t length) {
    static_assert(sizeof(WCHAR) == sizeof(uint16_t));
    ComPtr<ITfRange> range;
    if (!composition_ || FAILED(composition_->GetRange(range.Put()))) return;
    range->SetText(cookie, 0, reinterpret_cast<const WCHAR*>(text), static_cast<LONG>(length));
    if (compositionContext_) MoveCursorToEnd(cookie, compositionContext_.Get(), range.Get());
}

void TextService::EndComposition(TfEditCookie cookie) {
    ComPtr<ITfComposition> ending = std::move(composition_);
    composition_.Reset();
    compositionContext_.Reset();
    if (ending) ending->EndComposition(cookie);
}

STDMETHODIMP TextService::OnCompositionTerminated(TfEditCookie cookie, ITfComposition* composition) {
    if (!composition_) return S_OK;  // One we already let go of in Flush.
    // A finished syllable stays in the document. A prefix sign that never got
    // its consonant must not.
    ComPtr<ITfRange> range;
    if (kte_is_pending(engine_) && composition && SUCCEEDED(composition->GetRange(range.Put())))
        range->SetText(cookie, 0, nullptr, 0);
    composition_.Reset();
    compositionContext_.Reset();
    kte_reset(engine_);
    return S_OK;
}
