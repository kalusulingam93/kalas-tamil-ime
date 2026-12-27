// COM and TSF registration. Run elevated through regsvr32, once per bitness.
#include "globals.h"

namespace {

// IMMERSIVESUPPORT is what allows Start search, Settings and Store apps;
// SYSTRAYSUPPORT lists the IME in the Windows 8+ input switcher.
// SECUREMODE is deliberately absent: the IME has no business on the lock screen.
const GUID* const kCategories[] = {
    &GUID_TFCAT_TIP_KEYBOARD,
    &GUID_TFCAT_TIPCAP_IMMERSIVESUPPORT,
    &GUID_TFCAT_TIPCAP_SYSTRAYSUPPORT,
    &GUID_TFCAT_TIPCAP_UIELEMENTENABLED,
};

std::wstring ClsidKey() {
    wchar_t text[40] = {};
    StringFromGUID2(kClsidTextService, text, ARRAYSIZE(text));
    return std::wstring(L"SOFTWARE\\Classes\\CLSID\\") + text;
}

LSTATUS SetString(const std::wstring& key, const wchar_t* name, const std::wstring& value) {
    return RegSetKeyValueW(HKEY_LOCAL_MACHINE, key.c_str(), name, REG_SZ, value.c_str(),
                           static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
}

/// CoInitialize for the duration of a scope; tolerates an existing apartment.
struct ComScope {
    HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    ~ComScope() { if (SUCCEEDED(hr)) CoUninitialize(); }
};

}  // namespace

HRESULT RegisterServer() {
    const std::wstring dll = ModulePath();
    if (dll.empty()) return E_FAIL;

    const std::wstring key = ClsidKey();
    const std::wstring server = key + L"\\InprocServer32";
    LSTATUS status = SetString(key, nullptr, kDescription);
    if (status == ERROR_SUCCESS) status = SetString(server, nullptr, dll);
    if (status == ERROR_SUCCESS) status = SetString(server, L"ThreadingModel", L"Apartment");
    if (status != ERROR_SUCCESS) return HRESULT_FROM_WIN32(status);

    ComScope com;
    ComPtr<ITfInputProcessorProfileMgr> profiles;
    HRESULT hr = CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                  IID_ITfInputProcessorProfileMgr, profiles.PutVoid());
    if (FAILED(hr)) return hr;
    hr = profiles->RegisterProfile(kClsidTextService, kLangTamilIndia, kGuidProfile,
                                   kDescription, ARRAYSIZE(kDescription) - 1,
                                   dll.c_str(), static_cast<ULONG>(dll.size()),
                                   0 /* icon index */, nullptr, 0, TRUE, 0);
    if (FAILED(hr)) return hr;

    ComPtr<ITfCategoryMgr> categories;
    hr = CoCreateInstance(CLSID_TF_CategoryMgr, nullptr, CLSCTX_INPROC_SERVER,
                          IID_ITfCategoryMgr, categories.PutVoid());
    for (const GUID* category : kCategories) {
        if (FAILED(hr)) break;
        hr = categories->RegisterCategory(kClsidTextService, *category, kClsidTextService);
    }
    return hr;
}

void UnregisterServer() {
    ComScope com;
    ComPtr<ITfCategoryMgr> categories;
    if (SUCCEEDED(CoCreateInstance(CLSID_TF_CategoryMgr, nullptr, CLSCTX_INPROC_SERVER,
                                   IID_ITfCategoryMgr, categories.PutVoid()))) {
        for (const GUID* category : kCategories)
            categories->UnregisterCategory(kClsidTextService, *category, kClsidTextService);
    }
    ComPtr<ITfInputProcessorProfileMgr> profiles;
    if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                   IID_ITfInputProcessorProfileMgr, profiles.PutVoid()))) {
        profiles->UnregisterProfile(kClsidTextService, kLangTamilIndia, kGuidProfile, 0);
    }
    // UnregisterProfile leaves the text service's own key behind.
    ComPtr<ITfInputProcessorProfiles> services;
    if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                   IID_ITfInputProcessorProfiles, services.PutVoid()))) {
        services->Unregister(kClsidTextService);
    }
    RegDeleteTreeW(HKEY_LOCAL_MACHINE, ClsidKey().c_str());
}
