// The TSF text input processor: one instance per thread that uses the IME.
#pragma once
#include "globals.h"
#include "kalas_tamil_core.h"

class TextService final : public ITfTextInputProcessorEx,
                          public ITfThreadMgrEventSink,
                          public ITfKeyEventSink,
                          public ITfCompositionSink {
public:
    TextService();

    // IUnknown
    STDMETHODIMP QueryInterface(REFIID iid, void** out) override;
    STDMETHODIMP_(ULONG) AddRef() override;
    STDMETHODIMP_(ULONG) Release() override;

    // ITfTextInputProcessorEx
    STDMETHODIMP Activate(ITfThreadMgr* threadMgr, TfClientId clientId) override;
    STDMETHODIMP ActivateEx(ITfThreadMgr* threadMgr, TfClientId clientId, DWORD flags) override;
    STDMETHODIMP Deactivate() override;

    // ITfThreadMgrEventSink
    STDMETHODIMP OnInitDocumentMgr(ITfDocumentMgr*) override { return S_OK; }
    STDMETHODIMP OnUninitDocumentMgr(ITfDocumentMgr*) override { return S_OK; }
    STDMETHODIMP OnSetFocus(ITfDocumentMgr* focused, ITfDocumentMgr* previous) override;
    STDMETHODIMP OnPushContext(ITfContext*) override { return S_OK; }
    STDMETHODIMP OnPopContext(ITfContext*) override { return S_OK; }

    // ITfKeyEventSink
    STDMETHODIMP OnSetFocus(BOOL) override { return S_OK; }
    STDMETHODIMP OnTestKeyDown(ITfContext* context, WPARAM vk, LPARAM info, BOOL* eaten) override;
    STDMETHODIMP OnKeyDown(ITfContext* context, WPARAM vk, LPARAM info, BOOL* eaten) override;
    STDMETHODIMP OnTestKeyUp(ITfContext*, WPARAM, LPARAM, BOOL* eaten) override { return NotEaten(eaten); }
    STDMETHODIMP OnKeyUp(ITfContext*, WPARAM, LPARAM, BOOL* eaten) override { return NotEaten(eaten); }
    STDMETHODIMP OnPreservedKey(ITfContext*, REFGUID, BOOL* eaten) override { return NotEaten(eaten); }

    // ITfCompositionSink: the application ended the composition itself.
    STDMETHODIMP OnCompositionTerminated(TfEditCookie cookie, ITfComposition* composition) override;

private:
    enum class Action {
        Pass,
        PassAndFlush,
        Type,
        Backspace,
        /// Emulated contexts only: finish composing, then replay the key.
        FlushAndResend,
    };
    struct Key {
        Action action = Action::Pass;
        uint32_t ch = 0;
    };

    ~TextService();
    static HRESULT NotEaten(BOOL* eaten);

    void LoadEngine();
    Key Classify(ITfContext* context, WPARAM vk, LPARAM info) const;
    bool IsKeyboardDisabled(ITfContext* context) const;
    /// A classic control (EDIT and the like) that Windows adapts to TSF.
    static bool IsEmulated(ITfContext* context);
    static bool SystemTypes(WPARAM vk, UINT scan, uint32_t ch);
    static bool IsEaten(Action action);

    /// Finish composing in the context that owns the composition.
    void Flush();
    void Apply(TfEditCookie cookie, ITfContext* context, const KteOutput& out);
    int32_t CharacterBeforeCursor(TfEditCookie cookie, ITfContext* context) const;
    bool StartComposition(TfEditCookie cookie, ITfContext* context);
    void SetCompositionText(TfEditCookie cookie, const uint16_t* text, uint32_t length);
    void EndComposition(TfEditCookie cookie);

    LONG refs_ = 1;
    ComPtr<ITfThreadMgr> threadMgr_;
    TfClientId clientId_ = TF_CLIENTID_NULL;
    DWORD threadMgrCookie_ = TF_INVALID_COOKIE;
    KteEngine* engine_ = nullptr;
    ComPtr<ITfComposition> composition_;
    ComPtr<ITfContext> compositionContext_;
};
