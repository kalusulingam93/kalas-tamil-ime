// Real Win+Space in a real session; reports which keyboard a window ends up with.
#include "../src/globals.h"
#include <tlhelp32.h>
#include <cstdio>
#include <string>
HINSTANCE g_instance = nullptr;
static void Pump(DWORD ms){ULONGLONG e=GetTickCount64()+ms;do{MSG m;while(PeekMessageW(&m,0,0,0,PM_REMOVE)){TranslateMessage(&m);DispatchMessageW(&m);}Sleep(1);}while(GetTickCount64()<e);}
static void K(WORD vk,WORD sc,bool up,bool ext=false){INPUT i={};i.type=INPUT_KEYBOARD;i.ki.wVk=vk;i.ki.wScan=sc;i.ki.dwFlags=(up?KEYEVENTF_KEYUP:0)|(ext?KEYEVENTF_EXTENDEDKEY:0);SendInput(1,&i,sizeof i);}
static void WinSpace(){K(VK_LWIN,0x5B,false,true);Pump(150);K(VK_SPACE,0x39,false);Pump(60);K(VK_SPACE,0x39,true);Pump(400);K(VK_LWIN,0x5B,true,true);Pump(1500);}
static void Show(const char*what,HWND edit){
  ComPtr<ITfInputProcessorProfileMgr> p; TF_INPUTPROCESSORPROFILE f={};
  HRESULT hr=CoCreateInstance(CLSID_TF_InputProcessorProfiles,nullptr,CLSCTX_INPROC_SERVER,IID_ITfInputProcessorProfileMgr,p.PutVoid());
  if(SUCCEEDED(hr))hr=p->GetActiveProfile(GUID_TFCAT_TIP_KEYBOARD,&f);
  wchar_t t[64]={};GetWindowTextW(edit,t,64);std::string c;char b[8];for(wchar_t*q=t;*q;++q){snprintf(b,8,"%04X ",*q);c+=b;}
  HWND fg=GetForegroundWindow();wchar_t cls[64]={};GetClassNameW(fg,cls,64);
  printf("toggle %-22s active: type %lu lang %04X ours %d hkl %p | DLL %s | text %s| foreground %ls\n",what,(unsigned long)f.dwProfileType,f.langid,IsEqualCLSID(f.clsid,kClsidTextService)?1:0,(void*)GetKeyboardLayout(0),GetModuleHandleW(L"KalasTamilTypewriter.dll")?"loaded":"no",c.c_str(),cls);fflush(stdout);
}
int main(){
  CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);LoadLibraryW(L"Msftedit.dll");
  HWND w=CreateWindowExW(WS_EX_TOPMOST,L"STATIC",L"toggle test",WS_OVERLAPPEDWINDOW|WS_VISIBLE,50,50,600,300,0,0,0,0);
  HWND e=CreateWindowExW(0,L"RICHEDIT50W",L"",WS_CHILD|WS_VISIBLE|ES_MULTILINE,10,10,560,200,w,0,0,0);
  for(int i=0;i<20&&GetForegroundWindow()!=w;++i){SetForegroundWindow(w);Pump(100);} SetFocus(e);Pump(800);
  Show("start",e);
  for(int i=1;i<=4;++i){WinSpace();if(GetForegroundWindow()!=w){SetForegroundWindow(w);SetFocus(e);Pump(300);}SetWindowTextW(e,L"");K('F',0x21,false);K('F',0x21,true);Pump(300);K(VK_SPACE,0x39,false);K(VK_SPACE,0x39,true);Pump(300);char n[24];snprintf(n,24,"after Win+Space %d",i);Show(n,e);}
}
