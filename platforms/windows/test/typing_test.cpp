// Types into real edit controls through the installed keyboard and compares the
// text. Needs an interactive desktop and the keyboard registered.
#include "../src/globals.h"
#include <richedit.h>
#include <cstdio>
#include <string>

HINSTANCE g_instance = nullptr;  // referenced by globals.h only

namespace {

struct Case { const char* keys; const wchar_t* want; };
// '<' in keys is itself; \b is Backspace.
const Case kCases[] = {
    {"jpk;H ", L"\u0BA4\u0BAE\u0BBF\u0BB4\u0BCD "},                           // தமிழ்
    {"bfh nfh bfs ", L"\u0B95\u0BCA \u0B95\u0BCB \u0B95\u0BCC "},             // கொ கோ கௌ
    {"bkh;jj;k ", L"\u0BAE\u0BCA\u0BA4\u0BCD\u0BA4\u0BAE\u0BCD "},            // மொத்தம்
    {"n]h;ll;y ", L"\u0BB9\u0BCB\u0B9F\u0BCD\u0B9F\u0BB2\u0BCD "},            // ஹோட்டல்
    {"A500 50% ", L"\u20B9500 50% "},
    {"f;\bf ", L"\u0B95\u0B95 "},                                               // cancelled pulli
    {"bfh\b\b\bm ", L"\u0B85 "},                                                // composition undone
    {"mf\b\b ", L" "},                                                          // into finished text
    {"f; ", L"\u0B95 "},                                                        // pulli dropped
    {"f\rm ", L"\u0B95\r\n\u0B85 "},                                            // Enter while composing
    {"1234567890-= #%&*()+ ", L"1234567890-= #%&*()+ "},
    {"(f) f(m) ", L"(\u0B95) \u0B95(\u0B85) "},                                 // brackets around and inside words
    {"$^ ^ ", L"\u0B9C\u0BC2 ^ "},                                               // ஜூ
    {":L 10:30 ", L"\u0B9F\u0BC2 10:30 "},                                     // டூ
};

void Pump(DWORD ms) {
    const ULONGLONG end = GetTickCount64() + ms;
    do {
        MSG msg;
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        Sleep(1);
    } while (GetTickCount64() < end);
}

void Send(WORD scan, bool up) {
    INPUT in = {};
    in.type = INPUT_KEYBOARD;
    in.ki.wScan = scan;
    in.ki.dwFlags = KEYEVENTF_SCANCODE | (up ? KEYEVENTF_KEYUP : 0);
    if (SendInput(1, &in, sizeof in) != 1) printf("SendInput failed: %lu\n", GetLastError());
}

void Type(char c) {
    struct Row { WORD first; const char* plain; const char* shift; };
    static const Row rows[] = {{2, "1234567890-=\b", "!@#$%^&*()_+"}, {16, "qwertyuiop[]\r", "QWERTYUIOP{}"},
                               {30, "asdfghjkl;'`", "ASDFGHJKL:\"~"}, {43, "\\zxcvbnm,./", "|ZXCVBNM<>?"}, {57, " ", ""}};
    for (const Row& r : rows) {
        for (int shifted = 0; shifted < 2; ++shifted) {
            const char* p = strchr(shifted ? r.shift : r.plain, c);
            if (!p) continue;
            const WORD scan = static_cast<WORD>(r.first + (p - (shifted ? r.shift : r.plain)));
            if (shifted) Send(0x2A, false);
            Send(scan, false);
            Send(scan, true);
            if (shifted) Send(0x2A, true);
            Pump(25);
            return;
        }
    }
    printf("no key for %c\n", c);
}

std::string Codes(const std::wstring& s) {
    std::string out;
    char b[8];
    for (wchar_t c : s) { snprintf(b, sizeof b, "%04X ", static_cast<unsigned>(c)); out += b; }
    return out;
}

bool Foreground(HWND window, HWND edit) {
    for (int i = 0; i < 20 && GetForegroundWindow() != window; ++i) {
        SetForegroundWindow(window);
        Pump(100);
    }
    SetFocus(edit);
    Pump(200);
    return GetForegroundWindow() == window;
}

}  // namespace

int main() {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    LoadLibraryW(L"Msftedit.dll");
    HWND window = CreateWindowExW(WS_EX_TOPMOST, L"STATIC", L"typing test", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                                  50, 50, 600, 300, nullptr, nullptr, nullptr, nullptr);
    int failures = 0;
    for (const wchar_t* layout : {L"00000409", L"00000449"})
    for (const wchar_t* cls : {L"EDIT", L"RICHEDIT50W"}) {
        HWND edit = CreateWindowExW(0, cls, L"", WS_CHILD | WS_VISIBLE | ES_MULTILINE, 10, 10, 560, 200,
                                    window, nullptr, nullptr, nullptr);
        if (!Foreground(window, edit)) printf("warning: the test window is not in the foreground\n");

        // Windows puts one of its own keyboards underneath: try with both. Before ours: choosing one
        // switches ours off.
        const HKL wanted = LoadKeyboardLayoutW(layout, KLF_ACTIVATE);
        Pump(300);
        ComPtr<ITfInputProcessorProfileMgr> profiles;
        HRESULT hr = CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                      IID_ITfInputProcessorProfileMgr, profiles.PutVoid());
        const char* under = getenv("KALAS_UNDER");
        if (SUCCEEDED(hr) && under && !strcmp(under, "substitute")) {
            const wchar_t dll[] = L"C:\\Program Files\\KALAS\\TamilTypewriter\\x64\\KalasTamilTypewriter.dll";
            const HRESULT again = profiles->RegisterProfile(
                kClsidTextService, kLangTamilIndia, kGuidProfile, kDescription, ARRAYSIZE(kDescription) - 1, dll,
                ARRAYSIZE(dll) - 1, 0, LoadKeyboardLayoutW(L"00000449", 0), 0, TRUE, 0);
            printf("substitute: 0x%08lX\n", static_cast<unsigned long>(again));
        }
        if (SUCCEEDED(hr))
            hr = profiles->ActivateProfile(TF_PROFILETYPE_INPUTPROCESSOR, kLangTamilIndia, kClsidTextService, kGuidProfile, nullptr,
                                           TF_IPPMF_FORPROCESS | TF_IPPMF_ENABLEPROFILE | TF_IPPMF_DONTCARECURRENTINPUTLANGUAGE);
        Pump(300);
        printf("%ls: activate 0x%08lX, DLL %s\n", cls, static_cast<unsigned long>(hr),
               GetModuleHandleW(L"KalasTamilTypewriter.dll") ? "loaded" : "NOT LOADED");
        printf("layout %ls: wanted %p, active %p; shifted number row of the first:", layout, static_cast<void*>(wanted),
               static_cast<void*>(GetKeyboardLayout(0)));
        for (UINT scan = 2; scan <= 13; ++scan) {
            BYTE state[256] = {};
            state[VK_SHIFT] = state[VK_LSHIFT] = 0x80;
            WCHAR t[8] = {};
            const int n = ToUnicodeEx(MapVirtualKeyExW(scan, MAPVK_VSC_TO_VK, wanted), scan, state, t, 8, 4, wanted);
            printf(" [%s]", Codes(std::wstring(t, n > 0 ? n : 0)).c_str());
        }
        printf("\n");

        for (const Case& c : kCases) {
            SetWindowTextW(edit, L"");
            Pump(50);
            for (const char* p = c.keys; *p; ++p) Type(*p);
            Pump(100);
            wchar_t text[256] = {};
            GetWindowTextW(edit, text, 256);
            const bool ok = std::wstring(text) == c.want;
            failures += !ok;
            printf("%s  %-14s want %s| got %s\n", ok ? "ok  " : "FAIL", *c.keys == 'b' && c.keys[1] == 'f' && c.keys[3] == '\b' ? "bfh<BS>x3 m" : c.keys,
                   Codes(c.want).c_str(), Codes(text).c_str());
        }
        DestroyWindow(edit);
    }
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
}
