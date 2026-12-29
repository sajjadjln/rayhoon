// cl /O2 /EHsc win.cpp user32.lib gdi32.lib
#include <windows.h>
#include <chrono>
#include <psapi.h>
#include <cwchar>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <cstring>
HWND panel,field;
void sample(int seconds){
 PROCESS_MEMORY_COUNTERS_EX c={}; c.cb=sizeof(c);
 if(!GetProcessMemoryInfo(GetCurrentProcess(),(PROCESS_MEMORY_COUNTERS*)&c,sizeof(c)))exit(4);
 FILETIME created,exitTime,kernel,user;
 if(!GetProcessTimes(GetCurrentProcess(),&created,&exitTime,&kernel,&user))exit(5);
 auto secondsOf=[](FILETIME f){ULARGE_INTEGER u;u.LowPart=f.dwLowDateTime;u.HighPart=f.dwHighDateTime;return u.QuadPart/1e7;};
 // Count non-shared resident pages separately from private commit.
 DWORD bytes=1<<20;
 std::vector<unsigned char> data;
 for(;;){
 data.resize(bytes);
 if(QueryWorkingSet(GetCurrentProcess(),data.data(),bytes))break;
 if(GetLastError()!=ERROR_BAD_LENGTH || bytes>=(1u<<27))exit(6);
 bytes*=2;
 }
 auto ws=reinterpret_cast<PSAPI_WORKING_SET_INFORMATION*>(data.data());
 SIZE_T count=0;
 for(SIZE_T i=0;i<ws->NumberOfEntries;i++)if(!ws->WorkingSetInfo[i].Shared)count++;
 SYSTEM_INFO si; GetSystemInfo(&si);
 printf("%d,%llu,%.6f,%zu,%zu,%zu\n",seconds,GetTickCount64(),secondsOf(kernel)+secondsOf(user),count*si.dwPageSize,c.WorkingSetSize,c.PrivateUsage);fflush(stdout);
}
void pump(DWORD ms){
 auto until=GetTickCount64()+ms;
 MSG msg;
 do{
 while(PeekMessage(&msg,NULL,0,0,PM_REMOVE)){
 if(msg.message==WM_QUIT)exit(7);
 TranslateMessage(&msg);DispatchMessage(&msg);
 }
 auto now=GetTickCount64();if(now>=until)break;
 MsgWaitForMultipleObjects(0,NULL,FALSE,(DWORD)(until-now),QS_ALLINPUT);
 }while(true);
}
void show(){
 ShowWindow(panel,SW_SHOW);
 SetForegroundWindow(panel);
 SetFocus(field);
 UpdateWindow(panel);
}
LRESULT CALLBACK handler(HWND h,UINT m,WPARAM w,LPARAM l){
 if(m==WM_HOTKEY){
  if(IsWindowVisible(panel)) ShowWindow(panel,SW_HIDE); else show();
  return 0;
 }
 if(m==WM_CLOSE){PostQuitMessage(0);return 0;}
 return DefWindowProcW(h,m,w,l);
}
void create(){
 panel=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_TOPMOST,L"RayTest",L"Rayhoon",WS_POPUP,
 (GetSystemMetrics(SM_CXSCREEN)-620)/2,150,620,328,NULL,NULL,GetModuleHandle(NULL),NULL);
 field=CreateWindowW(L"EDIT",L"",WS_CHILD|WS_VISIBLE|ES_AUTOHSCROLL,8,5,604,38,panel,NULL,NULL,NULL);
 const wchar_t* labels[]={L"Calendar",L"Calculator",L"Camera",L"Mail",L"Maps",L"Notes",L"Terminal"};
 for(int i=0;i<7;i++)CreateWindowW(L"STATIC",labels[i],WS_CHILD|WS_VISIBLE,12,48+i*40,596,40,panel,NULL,NULL,NULL);
}
int main(int argc,char** argv){
 SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
 WNDCLASSW c={}; c.lpfnWndProc=handler;c.hInstance=GetModuleHandle(NULL);c.hbrBackground=(HBRUSH)(COLOR_WINDOW+1);c.lpszClassName=L"RayTest";
 if(!RegisterClassW(&c))return 1;
 HWND host=CreateWindowW(c.lpszClassName,L"",0,0,0,0,0,HWND_MESSAGE,NULL,c.hInstance,NULL);
 if(!RegisterHotKey(host,1,MOD_CONTROL|MOD_ALT|MOD_SHIFT|MOD_NOREPEAT,'Y'))return 2;
 create();show();MSG msg;
 if(argc>1 && !strcmp(argv[1],"manual")){
 while(GetMessage(&msg,NULL,0,0)>0){TranslateMessage(&msg);DispatchMessage(&msg);}
 return 0;
 }
 if(!field||!panel)return 3;
 if(argc>1 && !strcmp(argv[1],"idle")){
 puts("phase,tickMs,cpuSeconds,privateResidentBytes,workingSetBytes,privateCommitBytes");
 sample(0);ShowWindow(panel,SW_HIDE);
 int prev=0;for(int t:{1,60,660,1800}){pump((t-prev)*1000);sample(t);prev=t;}
 return 0;
 }
 if(argc>1 && !strcmp(argv[1],"input")){
 puts("id,correct,focus");
 const wchar_t* tests[]={L"calendar",L"東京",L"کتاب",L"📚",L"cafe\u0301"};
 for(int i=0;i<10000;i++){
 SetWindowTextW(field,L"");auto text=tests[i%5];
 for(auto p=text;*p;p++)SendMessageW(field,WM_CHAR,*p,1);
 wchar_t value[32]={};GetWindowTextW(field,value,32);
 printf("%d,%d,%d\n",i,!wcscmp(value,text),GetFocus()==field && GetForegroundWindow()==panel);
 if(i%50==0)pump(1);
 }
 return 0;
 }
 if(argc>1 && !strcmp(argv[1],"cycles")){
 puts("phase,tickMs,cpuSeconds,privateResidentBytes,workingSetBytes,privateCommitBytes");
 for(int i=1;i<=1000;i++){
 ShowWindow(panel,SW_HIDE);show();pump(1);
 if(i==1||i==100||i==1000)sample(i);
 }
 return 0;
 }
 puts("session,mode,ms,focus");
 for(int s=1;s<=3;s++)for(int i=0;i<40;i++){
 bool rebuild=((i/2+s+i%2)%2)==0;
 ShowWindow(panel,SW_HIDE);
 pump(60);
 auto start=std::chrono::steady_clock::now();
 if(rebuild){DestroyWindow(panel);create();}
 show();
 while(PeekMessage(&msg,NULL,0,0,PM_REMOVE)){TranslateMessage(&msg);DispatchMessage(&msg);}
 double ms=std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-start).count();
 printf("%d,%s,%.5f,%s\n",s,rebuild?"rebuild":"retain",ms,GetForegroundWindow()==panel&&GetFocus()==field?"true":"false");
 }
 UnregisterHotKey(host,1);
}
