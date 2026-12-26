#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <msctf.h>
#include <string>

// Change these only for a product that must install side by side with this one.
// {E3BC993D-804F-4F9D-8D4A-8B350F5494DF}
inline constexpr GUID kClsidTextService = {0xe3bc993d, 0x804f, 0x4f9d, {0x8d, 0x4a, 0x8b, 0x35, 0x0f, 0x54, 0x94, 0xdf}};
// {06FA42D2-CAE5-4A9A-8DF1-AB0B7B9D26B8}
inline constexpr GUID kGuidProfile = {0x06fa42d2, 0xcae5, 0x4a9a, {0x8d, 0xf1, 0xab, 0x0b, 0x7b, 0x9d, 0x26, 0xb8}};

inline constexpr LANGID kLangTamilIndia = 0x0449;
inline constexpr wchar_t kDescription[] = L"Kalas_Tamil (OT)";
inline constexpr wchar_t kLayoutFile[] = L"tamil-old-typewriter.json";

extern HINSTANCE g_instance;
void DllAddRef();
void DllRelease();

/// Directory holding this DLL, with a trailing backslash.
std::wstring ModuleDirectory();
std::wstring ModulePath();

HRESULT RegisterServer();
void UnregisterServer();

/// Minimal owning COM pointer, to avoid depending on ATL or WRL.
template <class T>
class ComPtr {
public:
    ComPtr() = default;
    explicit ComPtr(T* p) : p_(p) { if (p_) p_->AddRef(); }
    ComPtr(const ComPtr& o) : ComPtr(o.p_) {}
    ComPtr(ComPtr&& o) noexcept : p_(o.p_) { o.p_ = nullptr; }
    ComPtr& operator=(ComPtr o) noexcept { std::swap(p_, o.p_); return *this; }
    ~ComPtr() { Reset(); }

    void Reset() { if (T* p = p_) { p_ = nullptr; p->Release(); } }
    T* Get() const { return p_; }
    T* operator->() const { return p_; }
    explicit operator bool() const { return p_ != nullptr; }
    /// For out parameters; releases the current pointer first.
    T** Put() { Reset(); return &p_; }
    void** PutVoid() { return reinterpret_cast<void**>(Put()); }

private:
    T* p_ = nullptr;
};
