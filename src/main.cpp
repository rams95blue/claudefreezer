#include <windows.h>
#include "options.h"
#include <shellapi.h>
#include <appmodel.h>
#include <sddl.h>
#include <stdio.h>
#include <wchar.h>
#include <strsafe.h>
#define countof(a) (sizeof(a)/sizeof(a[0]))
#define fmt(a,...) StringCchPrintfW(a,countof(a),__VA_ARGS__)
#define cp(a,b) StringCchCopyW(a,countof(a),b)
const wchar_t family[]=L"Claude_pzs8sxrjxfjjc",reg[]=L"SOFTWARE\\ClaudeFreezer81C2";
HINSTANCE inst;
bool elevated(){
 HANDLE t; TOKEN_ELEVATION e={}; DWORD n;
 if(!OpenProcessToken(GetCurrentProcess(),TOKEN_QUERY,&t))return false;
 GetTokenInformation(t,TokenElevation,&e,sizeof(e),&n);CloseHandle(t);return e.TokenIsElevated;
}
int worker(LPCWSTR mode,int g,int len,int cow,ULONGLONG request,bool recovery){
 if(!elevated())return 10;
 WCHAR sys[MAX_PATH],ps[512],cmd[2048],sidstr[256]=L"none";
 DWORD total=0;
 for(int i=201;i<=202;i++){
  HRSRC item=FindResourceW(inst,MAKEINTRESOURCEW(i),RT_RCDATA);
  if(!item||!SizeofResource(inst,item))return 16;
  total+=SizeofResource(inst,item);
 }
 const char sep[]="\n#---FREEZER---#\n";
 total+=sizeof(sep)-1;
 if(total>=65536)return 16;
 GetSystemDirectoryW(sys,MAX_PATH);
 fmt(ps,L"%ls\\WindowsPowerShell\\v1.0\\powershell.exe",sys);
 auto f=(HRESULT(WINAPI*)(PCWSTR,PSID*))GetProcAddress(LoadLibraryExW(L"userenv.dll",0,LOAD_LIBRARY_SEARCH_SYSTEM32),"DeriveAppContainerSidFromAppContainerName");
 PSID sid=nullptr;LPWSTR s=nullptr;
 if(f&&SUCCEEDED(f(family,&sid))){
  if(ConvertSidToStringSidW(sid,&s)){cp(sidstr,s);LocalFree(s);}FreeSid(sid);
 }
 fmt(cmd,L"\"%ls\" -NoLogo -NoProfile -NonInteractive -Command \"try { $raw=[Console]::In.ReadToEnd(); if($raw.Length -ne %lu){throw 'Incomplete embedded script'}; $body=$raw -split '#---FREEZER---#',2; $source=$body[1]; . ([scriptblock]::Create($body[0])); & ([scriptblock]::Create($source)) '%ls' '%ls' '%d' '%ls' '%ls' '%ls' '%llu' '%ls'; exit 0 } catch { [Console]::Error.WriteLine($_.Exception.Message);exit 9 }\"",ps,total,mode,(g&1)?L"yes":L"no",len,cow?L"yes":L"no",sidstr,(g&2)?L"yes":L"no",request,recovery?L"yes":L"no");
 SECURITY_ATTRIBUTES sa={sizeof(sa),0,TRUE}; HANDLE in,send,out,recv;
 if(!CreatePipe(&in,&send,&sa,65536)||!CreatePipe(&recv,&out,&sa,65536))return 11;
 SetHandleInformation(send,HANDLE_FLAG_INHERIT,0);SetHandleInformation(recv,HANDLE_FLAG_INHERIT,0);
 STARTUPINFOW si={};si.cb=sizeof(si);si.dwFlags=STARTF_USESTDHANDLES;si.hStdInput=in;si.hStdOutput=si.hStdError=out;
 PROCESS_INFORMATION pi={};
 if(!CreateProcessW(ps,cmd,0,0,TRUE,CREATE_NO_WINDOW,0,sys,&si,&pi))return 12;
 CloseHandle(in);CloseHandle(out);CloseHandle(pi.hThread);
 bool sent=true;DWORD n;
 for(int i=202;i>=201;i--){
  HRSRC r=FindResourceW(inst,MAKEINTRESOURCEW(i),RT_RCDATA);
  auto ptr=LockResource(LoadResource(inst,r));DWORD size=SizeofResource(inst,r);
  if(!ptr||!WriteFile(send,ptr,size,&n,0)||n!=size){sent=false;break;}
  if(i==202&&(!WriteFile(send,sep,sizeof(sep)-1,&n,0)||n!=sizeof(sep)-1)){sent=false;break;}
 }
 CloseHandle(send);char buf[2048]={},err[2048]={};
 while(ReadFile(recv,buf,sizeof(buf)-1,&n,0)&&n){buf[n]=0;StringCchCopyA(err,2048,buf);}
 CloseHandle(recv);WaitForSingleObject(pi.hProcess,INFINITE);DWORD rc=9;GetExitCodeProcess(pi.hProcess,&rc);CloseHandle(pi.hProcess);
 if(!sent)rc=16;
 if(rc&&*err){
  WCHAR error[2048]={};MultiByteToWideChar(CP_OEMCP,0,err,-1,error,2048);
  RegSetKeyValueW(HKEY_LOCAL_MACHINE,reg,L"Error",REG_SZ,error,(DWORD)((wcslen(error)+1)*sizeof(WCHAR)));
 }
 return (int)rc;
}
int scale=96;
int px(int i){return MulDiv(i,scale,96);}
HWND win,buttons[15],activity;
HFONT normal,bold,head,large,tiny;
HANDLE job;
ULONGLONG requestID;
GuardChoices choices;
bool repairing=false,stopping=false,cow=false,launch=true,pendingLaunch,hidden=false;
int lengthIndex=1;
int minutes[]={15,60,240};
const COLORREF bg=RGB(12,17,24),panel=RGB(21,30,40),dim=RGB(159,179,197),ink=RGB(238,247,254),cyan=RGB(102,229,240),amber=RGB(255,190,103),green=RGB(121,231,179),line=RGB(42,57,72);
WCHAR version[100],pkg[512],state[128],detail[256],svc[128],last[100],message[220],prevPkg[512];
COLORREF accent;
NOTIFYICONDATAW tray={};
void read(LPCWSTR name,WCHAR* dst,DWORD size){
 DWORD cb=size*2;dst[0]=0;
 if(RegGetValueW(HKEY_LOCAL_MACHINE,reg,name,RRF_RT_REG_SZ,0,dst,&cb)!=ERROR_SUCCESS)dst[0]=0;
}
#define getv(n,d) read(L##n,d,countof(d))
void detect(){
 pkg[0]=0;cp(version,L"No current registration");
 UINT32 n=0,l=0;
 if(GetPackagesByPackageFamily(family,&n,0,&l,0)!=ERROR_INSUFFICIENT_BUFFER||!n||n>512||l>262144)return;
 PWSTR *names=(PWSTR*)calloc(n,sizeof(PWSTR));WCHAR *data=(WCHAR*)calloc(l,sizeof(WCHAR));if(!names||!data){free(names);free(data);return;}ULONGLONG best=0;
 if(!GetPackagesByPackageFamily(family,&n,names,&l,data)){
  for(UINT32 i=0;i<n;i++){
   BYTE b[4096];UINT32 sz=sizeof(b);
   if(!PackageIdFromFullName(names[i],PACKAGE_INFORMATION_BASIC,&sz,b)){
    auto id=(PACKAGE_ID*)b;auto v=id->version;
    if(v.Version>=best&&(!id->resourceId||!*id->resourceId)){
     best=v.Version;cp(pkg,names[i]);fmt(version,L"%u.%u.%u.%u",v.Major,v.Minor,v.Build,v.Revision);
    }
   }
  }
 }
 free(names);free(data);
}
bool startClaude(){
 if(elevated()||!*pkg)return false;
 PACKAGE_INFO_REFERENCE ref;
 if(OpenPackageInfoByFullName(pkg,0,&ref))return false;
 UINT32 size=0,n=0;bool ok=false;
 if(GetPackageApplicationIds(ref,&size,0,&n)==ERROR_INSUFFICIENT_BUFFER&&size&&size<262144){
  BYTE *b=(BYTE*)malloc(size);if(!b){ClosePackageInfo(ref);return false;}
  if(!GetPackageApplicationIds(ref,&size,b,&n)&&n){
   WCHAR path[1024];fmt(path,L"shell:AppsFolder\\%ls",((PWSTR*)b)[0]);
   ok=(INT_PTR)ShellExecuteW(win,L"open",path,0,0,SW_SHOWNORMAL)>32;
  }
  free(b);
 }
 ClosePackageInfo(ref);return ok;
}
void refresh(){
 WCHAR locks[16],lockState[32],guardResult[24];getv("FileGuard",locks);getv("FileState",lockState);getv("GuardResult",guardResult);
 WCHAR mode[40],result[40],mon[12],until[48],stamp[48],builds[4096];
 getv("Mode",mode);getv("Result",result);getv("Guard",mon);getv("Until",until);getv("Last",stamp);getv("Builds",builds);
 detect();
 if(*pkg&&*prevPkg&&wcscmp(pkg,prevPkg)){
  cp(message,L"New Claude build detected. Check protection in Activity.");
  tray.uFlags=NIF_INFO;cp(tray.szInfoTitle,L"Claude build changed");cp(tray.szInfo,version);Shell_NotifyIconW(NIM_MODIFY,&tray);
 }
 if(*pkg)cp(prevPkg,pkg);
 bool active=!wcscmp(mon,L"yes"),changed=*pkg&&*builds&&!wcsstr(builds,pkg);
 bool fileOn=!wcscmp(locks,L"yes");
 bool legacy=!*locks&&*lockState&&wcscmp(lockState,L"Released");
 fmt(last,L"Applied    /    Watcher %ls    /    Files %ls    /    %ls",active?L"ON":L"OFF",legacy?L"legacy":fileOn?L"ON":L"OFF",*stamp?stamp:L"--");
 bool stopped=false;
 cp(svc,L"Unavailable");
 auto scm=OpenSCManagerW(0,0,SC_MANAGER_CONNECT);
 if(scm){
  auto h=OpenServiceW(scm,L"CoworkVMService",SERVICE_QUERY_STATUS|SERVICE_QUERY_CONFIG);
  if(h){
   SERVICE_STATUS ss={};BYTE buf[8192];DWORD size;
   if(QueryServiceStatus(h,&ss)&&QueryServiceConfigW(h,(QUERY_SERVICE_CONFIGW*)buf,sizeof(buf),&size)){
    DWORD m=((QUERY_SERVICE_CONFIGW*)buf)->dwStartType;
    stopped=ss.dwCurrentState==SERVICE_STOPPED&&m==SERVICE_DISABLED;
    fmt(svc,L"%ls  /  %ls",ss.dwCurrentState==SERVICE_RUNNING?L"Running":ss.dwCurrentState==SERVICE_STOPPED?L"Stopped":L"Changing",m==SERVICE_DISABLED?L"Disabled":m==SERVICE_AUTO_START?L"Automatic":L"Manual");
   }
   CloseServiceHandle(h);
  }else if(GetLastError()==ERROR_SERVICE_DOES_NOT_EXIST){cp(svc,L"Not installed");stopped=true;}
  CloseServiceHandle(scm);
 }
 accent=dim;cp(state,L"Ready");cp(detail,L"Choose Freeze to apply protection.");
 if(job){accent=cyan;cp(state,L"Applying changes...");cp(detail,L"Waiting for Windows to finish.");}
 else if(*result&&wcscmp(result,L"OK")){accent=amber;cp(state,L"Check required");cp(detail,L"Protection is unconfirmed. Open Activity for details.");}
 else if(changed&&wcscmp(mode,L"restore")){accent=amber;cp(state,L"Build changed");cp(detail,L"Reapply Freeze to cover the new build.");}
 else if(!wcscmp(mode,L"freeze")){
  if(stopped){accent=cyan;cp(state,L"Frozen");cp(detail,active?L"Watcher requested. Check Activity for its last scan.":L"Manual freeze. Reapply after Claude updates.");}
  else{accent=amber;cp(state,L"Service changed");cp(detail,L"Reapply Freeze and inspect Activity.");}
 }else if(!wcscmp(mode,L"open")){
  accent=green;cp(state,active?L"Timed access":L"Manual access");
  FILETIME ft;GetSystemTimeAsFileTime(&ft);
  LONGLONG left=_wtoi64(until)-((((LONGLONG)ft.dwHighDateTime<<32)|ft.dwLowDateTime)+504911232000000000LL);
  if(!active)cp(detail,L"Manual session. Freeze again when you finish.");
  else if(left<=0){cp(detail,L"Session expired. Waiting for the guard.");accent=amber;}
  else fmt(detail,L"Up to %lld min left. Guard checks every 2 min.",(left+599999999)/600000000);
 }else if(!wcscmp(mode,L"restore")){accent=green;cp(state,L"Unfrozen");cp(detail,L"Cleanup complete. No automatic refreeze.");}
 if(!job&&fileOn&&!wcscmp(mode,L"freeze")){
  WCHAR fs[32],ftm[40],amount[400];getv("FileState",fs);getv("FileTime",ftm);getv("FileSummary",amount);
  FILETIME ft;GetSystemTimeAsFileTime(&ft);
  LONGLONG now=(((LONGLONG)ft.dwHighDateTime<<32)|ft.dwLowDateTime)+504911232000000000LL;
  if(wcscmp(fs,L"OK")||!*ftm||now-_wtoi64(ftm)>600000000LL){
   accent=amber;cp(state,L"Check file guard");cp(detail,L"File locks unconfirmed. Review Activity or run Freeze.");
  }else if(!wcscmp(state,L"Frozen"))fmt(detail,L"File guard   /   %ls",amount);
 }
 WCHAR repairState[32];getv("RepairResult",repairState);
 if(!job&&!wcscmp(repairState,L"Partial")){accent=amber;cp(state,L"Check firewall");cp(detail,L"Repair incomplete. Open Activity for details.");}
 if(active&&!job){
  WCHAR t[40];getv("Heartbeat",t);
  FILETIME ft;GetSystemTimeAsFileTime(&ft);
  LONGLONG now=(((LONGLONG)ft.dwHighDateTime<<32)|ft.dwLowDateTime)+504911232000000000LL;
  if(!*t||now-_wtoi64(t)>3600000000LL){accent=amber;cp(state,L"Guard overdue");cp(detail,L"No check in 6 minutes. Reapply or review Activity.");}
 }
 if(!job&&legacy){
  accent=amber;cp(state,L"Legacy file guard");cp(detail,L"Use Stop guards to remove older tasks and file locks.");
 }
 if(!job&&*guardResult&&wcscmp(guardResult,L"OK")){
  accent=amber;cp(state,L"Check guards");cp(detail,L"Task changes unconfirmed. See Activity or retry Stop guards.");
 }
 InvalidateRect(win,0,FALSE);
}
bool dialog(LPCWSTR,LPCWSTR,bool,bool);
void act(int id){
 if(job)return;
 WCHAR msg[1500];
 if(id==3&&!choices.watcher){
  dialog(L"Watcher is off",L"Temporary access needs the update watcher to refreeze Claude. Select Update watcher first, or choose Unfreeze for manual access.\r\n\r\nNo settings changed.",false,true);return;
 }
 if(id==14)fmt(msg,L"STOP GUARDS   /   All accounts\n\nRemove both Freezer tasks, including older versions. Release file locks and cancel any timer.\n\nFirewall, package and Cowork settings stay as they are. An open session will stay open until you freeze it manually.");
 if(id==1)fmt(msg,L"FREEZE   /   All accounts\n\nClose Claude and helpers, forcibly if needed. Save work first.\nDisable the package and Cowork service. If Windows denies service configuration, try saving Cowork Start=4 in HKLM. A restart may be needed.\nBlock traffic and save matching outbound allowances before disabling them.\n\n%ls\n\n%ls",choices.watcher?L"Watcher ON: SYSTEM checks at boot and every 2 minutes.":L"Watcher OFF: remove previous watcher. Reapply Freeze after updates.",choices.files?L"File guard ON: SYSTEM locks files every 15 seconds. Updates can be delayed.":L"File guard OFF: remove previous file task and release locks.");
 if(id==2)fmt(msg,L"UNFREEZE   /   All Windows accounts\n\n1. Release file locks and remove both Freezer tasks.\n2. Clear only package blocks set by Freezer.\n3. Restore the original Cowork startup setting and eligible running state. This can stop Cowork. Save work first.\n4. Restore only the outbound allowances disabled by Freezer.\n5. Delete Freezer firewall rules and verify cleanup.\n6. %ls\n\nNo timer or automatic refreeze. Local activity history is retained.",launch?L"Launch Claude after successful checks.":L"Keep Claude closed if it is currently closed.");
 if(id==3)fmt(msg,L"TEMPORARY ACCESS   /   %d minutes   /   All accounts\n\nRestore saved outbound allowances and clear Freezer blocks. %ls\nRelease file locks. Enable the SYSTEM watcher at boot and every 2 minutes. %ls\nIt can forcibly close Claude after exit, timeout or reboot. Save work first.\n\n%ls",minutes[lengthIndex],cow?L"Start Cowork.":L"Keep Cowork disabled.",choices.files?L"Start the file guard at refreeze.":L"File guard stays off.",launch?L"Launch Claude after checks.":L"Open Claude manually within four minutes.");
 if(id==12)fmt(msg,L"SCAN & REPAIR   /   Windows Firewall\n\nFrozen: verify blocks, replace damaged rules and disable matching outbound allows.\n\nUnfrozen or timed: restore saved allows and remove leftover Freezer blocks. No saved mode: inventory only.\n\nCompare local and active policy. Leave unrelated rules and ambiguous names alone. No service, package, timer or task changes.");
 WCHAR formatted[2000];int pos=0;
 for(int i=0;msg[i]&&pos<1997;++i){if(msg[i]==L'\n')formatted[pos++]=L'\r';formatted[pos++]=msg[i];}formatted[pos]=0;
 if(!dialog(id==14?L"Stop both guards?":id==12?L"Scan & Repair?":id==1?L"Freeze Claude?":id==2?L"Unfreeze Claude?":L"Start temporary access?",formatted,true,true))return;
 bool recovery=false;
 if(id==2){
  WCHAR base[32],marker[32];getv("Original",base);getv("ServiceFallback",marker);
  DWORD current=0,size=sizeof(current);
  LONG status=RegGetValueW(HKEY_LOCAL_MACHINE,L"SYSTEM\\CurrentControlSet\\Services\\CoworkVMService",L"Start",RRF_RT_REG_DWORD,0,&current,&size);
  if((status!=ERROR_SUCCESS||current==4)&&wcscmp(marker,L"yes")&&(!wcscmp(base,L"Auto")||!wcscmp(base,L"Manual"))){
   fmt(msg,L"Saved Cowork startup: %ls.\r\n\r\nFreezer cannot confirm who disabled startup. It may have been changed in Autoruns or by an older version.\r\n\r\nContinue to restore this saved mode, including writing CoworkVMService\\Start if Windows denies service configuration. A restart may be needed.\r\n\r\nCancel leaves all settings unchanged.",base);
   if(!dialog(L"Recover Cowork startup?",msg,true,true))return;
   recovery=true;
  }
 }
 int action=id==14?6:id==12?5:id==3?4:id;
 FILETIME now;GetSystemTimeAsFileTime(&now);requestID=(((ULONGLONG)now.dwHighDateTime<<32)|now.dwLowDateTime)^GetCurrentProcessId();
 WCHAR self[32768],args[128];GetModuleFileNameW(0,self,countof(self));fmt(args,L"/apply %d %d %d %d %llu %d",action,choices.flags(action),lengthIndex,cow?1:0,requestID,recovery?1:0);
 SHELLEXECUTEINFOW se={};se.cbSize=sizeof(se);se.lpVerb=L"runas";se.lpFile=self;se.lpParameters=args;se.hwnd=win;se.fMask=SEE_MASK_NOCLOSEPROCESS;se.nShow=SW_HIDE;
 if(!ShellExecuteExW(&se)||!se.hProcess){fmt(message,L"Approval cancelled or unavailable  /  %lu",GetLastError());InvalidateRect(win,0,FALSE);return;}
 job=se.hProcess;repairing=id==12;stopping=id==14;pendingLaunch=(id==2||id==3)&&launch;for(int j=12;j<=14;j++)EnableWindow(buttons[j],FALSE);message[0]=0;
 for(int i=1;i<=7;i++)EnableWindow(buttons[i],FALSE);
 refresh();
}
void box(HDC dc,int x,int y,int w,int h,COLORREF color,int radius=12){
 HBRUSH b=CreateSolidBrush(color);auto o=SelectObject(dc,b);auto p=SelectObject(dc,GetStockObject(NULL_PEN));
 Rectangle(dc,px(x),px(y),px(x+w),px(y+h));SelectObject(dc,p);SelectObject(dc,o);DeleteObject(b);
}
void label(HDC dc,int x,int y,int w,int h,LPCWSTR text,HFONT font,COLORREF color,int align=DT_LEFT){
 RECT r={px(x),px(y),px(x+w),px(y+h)};SelectObject(dc,font);SetTextColor(dc,color);SetBkMode(dc,TRANSPARENT);
 DrawTextW(dc,text,-1,&r,align|DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS|DT_NOPREFIX);
}
void paint(HDC d){
 box(d,0,0,601,655,bg,0);
 DrawIconEx(d,px(26),px(21),tray.hIcon,px(44),px(44),0,0,DI_NORMAL);
 label(d,82,17,300,31,L"Claude Freezer",head,ink);
 label(d,83,47,300,18,L"v1.4.2   /   WINDOWS x64",tiny,dim);
 
 box(d,26,84,548,167,panel,24);
 box(d,46,106,10,10,accent);
 label(d,65,99,350,24,L"PROTECTION STATUS",tiny,accent);
 label(d,46,122,513,48,state,large,ink);
 label(d,47,172,503,25,detail,normal,dim);
 box(d,46,207,505,1,line,0);
 label(d,47,214,500,28,last,normal,dim);
 label(d,28,262,240,23,L"INSTALLED BUILD",tiny,dim);
 label(d,306,262,262,23,L"COWORK SERVICE",tiny,dim);
 label(d,28,284,263,32,version,bold,ink);
 label(d,306,284,267,32,svc,bold,ink);
 label(d,28,390,540,22,L"OPTIONAL GUARDS    /    NEXT FREEZE OR TIMED SESSION",tiny,dim);
 label(d,28,464,540,22,choices.watcher?L"Watcher checks at boot and every 2 min. Timed access available.":L"Next freeze: no rule checks after the initial scan.",normal,choices.watcher?amber:dim);
 label(d,28,488,540,22,choices.files?L"File guard locks files while frozen. Updates may be delayed.":L"Next freeze: no continuous file locks.",normal,choices.files?amber:dim);
 box(d,28,518,544,1,line,0);
 label(d,27,592,545,25,*message?message:L"Stop guards removes old tasks without unfreezing Claude.",normal,*message?amber:dim);
 WCHAR outbound[300];getv("Outbound",outbound);
 label(d,27,618,545,23,*outbound?outbound:L"Freeze also disables Claude outbound allows across builds.",normal,cyan);
}
void drawButton(DRAWITEMSTRUCT *a){
 int i=a->CtlID;HDC d=a->hDC;int w=MulDiv(a->rcItem.right,96,scale),h=MulDiv(a->rcItem.bottom,96,scale);
 bool on=i==13?choices.files:i==4?choices.watcher:i==5?cow:i==6?launch:false;
 bool disabled=a->itemState&ODS_DISABLED;
 COLORREF fill=disabled?line:i==1?cyan:i==2?RGB(34,67,77):panel,fg=disabled?dim:i==1?bg:i==2?cyan:ink;
 if(a->itemState&ODS_SELECTED){fill=line;fg=cyan;}
 box(d,0,0,w+2,h+2,bg,0);box(d,0,0,w,h,fill,14);
 WCHAR text[100];GetWindowTextW(a->hwndItem,text,100);
 if((i>=4&&i<=6)||i==13){
  label(d,14,0,w-70,h,text,normal,fg);
  box(d,w-52,h/2-10,38,20,on?cyan:RGB(64,82,100),20);
  box(d,w-49+(on?18:0),h/2-7,14,14,on?bg:ink,14);
 }else{
  if(i==7){fmt(text,L"Timer   %d min",minutes[lengthIndex]);}
  label(d,0,0,w,h,text,i<3?bold:normal,fg,DT_CENTER);
 }
 if(a->itemState&ODS_FOCUS){RECT r=a->rcItem;InflateRect(&r,-4,-4);DrawFocusRect(d,&r);}
}
struct Pop {
 LPCWSTR title,body;
 bool ask,warning,accepted;
 HWND view;
 HBRUSH brush;
};
LRESULT CALLBACK popupProc(HWND h,UINT m,WPARAM w,LPARAM l){
 auto x=(Pop*)GetWindowLongPtrW(h,GWLP_USERDATA);
 if(m==WM_CREATE){
  x=(Pop*)((CREATESTRUCT*)l)->lpCreateParams;
  SetWindowLongPtrW(h,GWLP_USERDATA,(LONG_PTR)x);
  x->brush=CreateSolidBrush(panel);
  x->view=CreateWindowExW(0,L"EDIT",L"",WS_CHILD|WS_VISIBLE|WS_TABSTOP|ES_MULTILINE|ES_AUTOVSCROLL|WS_VSCROLL|ES_READONLY,px(24),px(84),px(512),px(282),h,0,inst,0);
  SendMessageW(x->view,WM_SETFONT,(WPARAM)normal,FALSE);
  SendMessageW(x->view,EM_SETLIMITTEXT,120000,0);
  RECT pad={px(12),px(10),px(479),px(272)};SendMessageW(x->view,EM_SETRECT,0,(LPARAM)&pad);
  SetWindowTextW(x->view,x->body);
  SendMessageW(x->view,EM_SETSEL,0,0);
  CreateWindowW(L"BUTTON",x->ask?L"Cancel":L"Copy report",WS_CHILD|WS_VISIBLE|BS_OWNERDRAW|WS_TABSTOP,px(24),px(386),px(232),px(42),h,(HMENU)21,inst,0);
  CreateWindowW(L"BUTTON",x->ask?L"Continue":L"Close",WS_CHILD|WS_VISIBLE|BS_OWNERDRAW|WS_TABSTOP,px(272),px(386),px(264),px(42),h,(HMENU)1,inst,0);
  return 0;
 }
 if(!x)return DefWindowProcW(h,m,w,l);
 switch(m){
 case WM_ERASEBKGND:return 1;
 case WM_PAINT:{
  PAINTSTRUCT ps;HDC d=BeginPaint(h,&ps);
  box(d,0,0,562,454,bg,0);box(d,0,0,562,4,x->warning?amber:cyan,0);
  DrawIconEx(d,px(24),px(22),tray.hIcon,px(44),px(44),0,0,DI_NORMAL);
  label(d,82,15,450,22,x->ask?L"CLAUDE FREEZER   /   ALL ACCOUNTS":L"CLAUDE FREEZER   /   ACTIVITY",tiny,x->warning?amber:cyan);
  label(d,82,37,450,34,x->title,head,ink);
  EndPaint(h,&ps);return 0;}
 case WM_CTLCOLORSTATIC:case WM_CTLCOLOREDIT:
  SetBkColor((HDC)w,panel);SetTextColor((HDC)w,ink);return (LRESULT)x->brush;
 case WM_DRAWITEM:drawButton((DRAWITEMSTRUCT*)l);return TRUE;
 case WM_COMMAND:
  if(LOWORD(w)==21&&!x->ask){
   SendMessageW(x->view,EM_SETSEL,0,-1);SendMessageW(x->view,WM_COPY,0,0);
   SendMessageW(x->view,EM_SETSEL,0,0);return 0;
  }
  if(LOWORD(w)==1||LOWORD(w)==21||LOWORD(w)==IDCANCEL){
   x->accepted=LOWORD(w)==1;DestroyWindow(h);
  }return 0;
 case WM_DESTROY:DeleteObject(x->brush);return 0;
 }
 return DefWindowProcW(h,m,w,l);
}
bool dialog(LPCWSTR title,LPCWSTR msg,bool ask,bool warning){
 static bool busy=false;if(busy)return false;busy=true;
 WNDCLASSW wc={};wc.hInstance=inst;wc.lpfnWndProc=popupProc;wc.hCursor=LoadCursorW(0,IDC_ARROW);wc.lpszClassName=L"ClaudeFreezerPopup";RegisterClassW(&wc);
 Pop x={title,msg,ask,warning,false};RECT r;GetWindowRect(win,&r);
 int width=px(560),height=px(452);
 HWND h=CreateWindowExW(WS_EX_DLGMODALFRAME,wc.lpszClassName,title,WS_POPUP|WS_CLIPCHILDREN,(r.left+r.right-width)/2,(r.top+r.bottom-height)/2,width,height,win,0,inst,&x);
 if(h){
  EnableWindow(win,FALSE);ShowWindow(h,SW_SHOW);SetFocus(GetDlgItem(h,ask?21:1));
  MSG m;
  while(IsWindow(h)&&GetMessageW(&m,0,0,0)>0){
   if(m.message==WM_KEYDOWN){
    if(m.wParam==VK_ESCAPE){DestroyWindow(h);break;}
    if(m.wParam==VK_RETURN){if(GetFocus()!=x.view)SendMessageW(GetFocus(),BM_CLICK,0,0);continue;}
    if(m.wParam==VK_TAB){SetFocus(GetNextDlgTabItem(h,GetFocus(),GetKeyState(VK_SHIFT)<0));continue;}
   }
   TranslateMessage(&m);DispatchMessageW(&m);
  }
  EnableWindow(win,TRUE);SetActiveWindow(win);
 }
 busy=false;return x.accepted;
}

void button(int i,int x,int y,int w,int h,LPCWSTR text){
 buttons[i]=CreateWindowW(L"BUTTON",text,WS_VISIBLE|WS_CHILD|BS_OWNERDRAW|WS_TABSTOP,px(x),px(y),px(w),px(h),win,(HMENU)(INT_PTR)i,inst,0);
}
void logview(){
 static WCHAR hist[65536],err[8192],builds[4096],text[255000],files[46000],outbound[300],report[49000],watch[49000];
 getv("FileList",files);getv("Report",report);getv("GuardReport",watch);
 getv("Outbound",outbound);getv("Log",hist);getv("Error",err);getv("Builds",builds);
 fmt(text,L"CLAUDE FREEZER   /   ACTIVITY\r\n\r\nCurrent package: %ls\r\nLast scan: %ls\r\nCoworkVMService: %ls\r\n%ls\r\n\r\n%ls\r\nLatest warning: %ls\r\n\r\nLAST USER ACTION\r\n%ls\r\n\r\nFILE GUARD\r\n%ls\r\n\r\nLAST GUARD CHANGE\r\n%ls\r\n\r\nRECENT EVENTS\r\n%ls",pkg,builds,svc,last,*outbound?outbound:L"Outbound scan pending",*err?err:L"None",*report?report:L"No report",*files?files:L"No locks reported",*watch?watch:L"No changes",*hist?hist:L"No changes recorded.");
 ShowWindow(buttons[13],SW_HIDE);SetWindowTextW(activity,text);SendMessageW(activity,EM_SETSEL,0,0);for(int j=1;j<=7;j++)if(j!=3)ShowWindow(buttons[j],SW_HIDE);ShowWindow(activity,SW_SHOW);SetFocus(activity);SetWindowTextW(buttons[8],L"Back");
}
void show(){ShowWindow(win,SW_RESTORE);SetForegroundWindow(win);refresh();}
void command(int i){
 if(i==12||i==14||(i>0&&i<=3)){if(IsWindowVisible(activity))command(8);act(i);return;}
 switch(i){
 case 4:choices.watcher=!choices.watcher;message[0]=0;break;
 case 13:choices.files=!choices.files;message[0]=0;break;
 case 5:cow=!cow;break;
 case 6:launch=!launch;break;
 case 7:lengthIndex=(lengthIndex+1)%3;break;
 case 8:if(IsWindowVisible(activity)){ShowWindow(activity,SW_HIDE);ShowWindow(buttons[13],SW_SHOW);for(int j=1;j<=7;j++)if(j!=3)ShowWindow(buttons[j],SW_SHOW);SetWindowTextW(buttons[8],L"Activity");}else logview();break;
 case 9:ShellExecuteW(win,L"open",L"ms-settings:startupapps",0,0,SW_SHOWNORMAL);break;
 case 10:show();break;
 case 11:SendMessageW(win,WM_CLOSE,0,0);break;
 }
 InvalidateRect(win,0,FALSE);for(int j=4;j<=14;j++)if(buttons[j])InvalidateRect(buttons[j],0,FALSE);
}
HFONT font(int h,int weight){return CreateFontW(-px(h),0,0,0,weight,FALSE,FALSE,FALSE,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,h==12||h==34?L"Consolas":L"Segoe UI");}
LRESULT CALLBACK proc(HWND h,UINT m,WPARAM w,LPARAM l){
 static HBRUSH brush;static UINT restart=0;if(!restart)restart=RegisterWindowMessageW(L"TaskbarCreated");
 if(m==restart&&restart){tray.uFlags=NIF_ICON|NIF_MESSAGE|NIF_TIP;Shell_NotifyIconW(NIM_ADD,&tray);return 0;}
 switch(m){
 case WM_CREATE:{
  win=h;normal=font(15,400);bold=font(18,600);tiny=font(12,600);head=font(23,600);large=font(34,600);
  brush=CreateSolidBrush(panel);
  button(1,26,330,267,54,L"Freeze");button(2,307,330,267,54,L"Unfreeze");
  button(4,26,415,267,43,L"Update watcher");button(13,307,415,267,43,L"File guard");
  button(5,26,533,188,43,L"Timed Cowork");button(6,222,533,203,43,L"Launch on unlock");button(7,433,533,141,43,L"Timer");
  button(8,26,655,91,38,L"Activity");button(12,124,655,129,38,L"Scan & Repair");button(14,260,655,130,38,L"Stop guards");button(3,397,655,177,38,L"Temporary access");
  button(9,447,21,127,42,L"Startup apps");
  activity=CreateWindowExW(0,L"EDIT",L"",WS_CHILD|WS_VSCROLL|ES_READONLY|ES_MULTILINE|ES_AUTOVSCROLL|WS_TABSTOP,px(24),px(82),px(552),px(566),win,0,inst,0);
  SendMessageW(activity,EM_SETLIMITTEXT,260000,0);SendMessageW(activity,WM_SETFONT,(WPARAM)normal,TRUE);
  tray.cbSize=sizeof(tray);tray.hWnd=h;tray.uID=1;tray.uCallbackMessage=WM_APP+1;tray.hIcon=(HICON)LoadImageW(inst,MAKEINTRESOURCEW(1),IMAGE_ICON,64,64,LR_SHARED);tray.uFlags=NIF_MESSAGE|NIF_ICON|NIF_TIP;
  cp(tray.szTip,L"Claude Freezer");hidden=Shell_NotifyIconW(NIM_ADD,&tray);
  refresh();SetTimer(h,1,1000,0);return 0;}
 case WM_TIMER:{
  static int tick=0;
  if(job&&WaitForSingleObject(job,0)==WAIT_OBJECT_0){
   DWORD rc=1;GetExitCodeProcess(job,&rc);CloseHandle(job);job=0;
   for(int j=1;j<=7;j++)EnableWindow(buttons[j],TRUE);
   refresh();
   for(int j=12;j<=14;j++)EnableWindow(buttons[j],TRUE);
   WCHAR completed[32];if(stopping){getv("GuardResult",completed);}else if(repairing){getv("RepairResult",completed);}else{getv("Result",completed);}if(!rc&&wcscmp(completed,L"OK"))rc=15;
   static WCHAR summary[49000],error[8192],resultText[59000];
   WCHAR reportId[32];getv("ReportOwner",reportId);
   getv("Report",summary);getv("Error",error);
   if(!requestID||_wcstoui64(reportId,nullptr,10)!=requestID){
    if(!rc)rc=17;
    cp(summary,L"No matching result from the elevated worker. Review Activity before retrying.");
    error[0]=0;
   }
   if(stopping&&!rc){choices={};InvalidateRect(buttons[4],0,FALSE);InvalidateRect(buttons[13],0,FALSE);}
   if(rc){fmt(message,L"Action incomplete (%lu). Review Activity.",rc);show();}

   else if(pendingLaunch&&!startClaude())cp(message,L"Open Claude manually from the Start menu.");
   else cp(message,L"Completed. Open Activity for details.");
   fmt(resultText,L"%ls\r\n%ls\r\n%ls",message,rc&&!repairing&&!stopping?error:L"",*summary?summary:L"No action report returned.");
   if(IsIconic(win)||!IsWindowVisible(win))show();
   dialog(rc?L"Check required":stopping?L"Guards stopped":repairing?L"Firewall scan complete":L"Changes applied",resultText,false,rc!=0);
   InvalidateRect(win,0,FALSE);
  }else if(++tick%5==0&&!job&&IsWindowVisible(win)&&!IsIconic(win)){refresh();}
  return 0;}
 case WM_APP+1:
  if(l==WM_LBUTTONUP)show();
  if(l==WM_RBUTTONUP){
   HMENU menu=CreatePopupMenu();AppendMenuW(menu,0,10,L"Show Claude Freezer");AppendMenuW(menu,0,1,L"Freeze...");AppendMenuW(menu,0,2,L"Unfreeze...");AppendMenuW(menu,0,3,L"Temporary access...");AppendMenuW(menu,0,12,L"Scan && Repair...");AppendMenuW(menu,0,14,L"Stop guards...");AppendMenuW(menu,0,11,L"Exit window");
   POINT pt;GetCursorPos(&pt);SetForegroundWindow(h);int i=TrackPopupMenu(menu,TPM_RETURNCMD|TPM_RIGHTBUTTON,pt.x,pt.y,0,h,0);DestroyMenu(menu);if(i){show();command(i);}
  }return 0;
 case WM_SIZE:if(w==SIZE_MINIMIZED&&hidden)ShowWindow(h,SW_HIDE);return 0;
 case WM_COMMAND:if(HIWORD(w)==BN_CLICKED)command(LOWORD(w));return 0;
 case WM_DRAWITEM:drawButton((DRAWITEMSTRUCT*)l);return TRUE;
 case WM_CTLCOLORSTATIC:SetTextColor((HDC)w,ink);SetBkColor((HDC)w,panel);return (LRESULT)brush;
 case WM_ERASEBKGND:return 1;
 case WM_PAINT:{
  PAINTSTRUCT p;auto d=BeginPaint(h,&p);auto mem=CreateCompatibleDC(d);auto b=CreateCompatibleBitmap(d,px(600),px(715));auto old=SelectObject(mem,b);
  box(mem,0,0,602,717,bg,0);paint(mem);BitBlt(d,0,0,px(600),px(715),mem,0,0,SRCCOPY);SelectObject(mem,old);DeleteObject(b);DeleteDC(mem);EndPaint(h,&p);return 0;}
 case WM_CLOSE:if(job){MessageBeep(MB_ICONINFORMATION);return 0;}DestroyWindow(h);return 0;
 case WM_DESTROY:Shell_NotifyIconW(NIM_DELETE,&tray);PostQuitMessage(0);return 0;
 }
 return DefWindowProcW(h,m,w,l);
}
int WINAPI wWinMain(HINSTANCE app,HINSTANCE,LPWSTR args,int){
 inst=app;SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32);
 if(*args){
  int id,g,len,c,recovery=0;unsigned long long request=0;
  int fields=swscanf(args,L"/apply %d %d %d %d %llu %d",&id,&g,&len,&c,&request,&recovery);
  if((recovery&&(id!=2||recovery!=1))||fields<4||!validRequest(id,g,len,c))return 13;
  return worker(id==6?L"stop":id==5?L"repair":id==1?L"freeze":id==4?L"open":L"restore",g,minutes[len],c,request,recovery!=0);
 }

 CoInitializeEx(0,COINIT_APARTMENTTHREADED);
 HDC dc=GetDC(0);scale=GetDeviceCaps(dc,LOGPIXELSX);ReleaseDC(0,dc);
 RECT work;SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0);
 while(scale>65&&px(715)+60>work.bottom-work.top)--scale;
 WNDCLASSW wc={};wc.lpfnWndProc=proc;wc.hInstance=app;wc.hCursor=LoadCursorW(0,IDC_ARROW);wc.hIcon=LoadIconW(app,MAKEINTRESOURCEW(1));wc.lpszClassName=L"CF81C2";RegisterClassW(&wc);
 DWORD style=WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX|WS_CLIPCHILDREN;RECT r={0,0,px(600),px(715)};AdjustWindowRect(&r,style,FALSE);
 int width=r.right-r.left,height=r.bottom-r.top;
 HWND h=CreateWindowW(wc.lpszClassName,L"Claude Freezer",style,(work.right+work.left-width)/2,(work.bottom+work.top-height)/2,width,height,0,0,app,0);
 if(!h)return 1;
 auto dark=(HRESULT(WINAPI*)(HWND,DWORD,LPCVOID,DWORD))GetProcAddress(LoadLibraryExW(L"dwmapi.dll",0,LOAD_LIBRARY_SEARCH_SYSTEM32),"DwmSetWindowAttribute");
 BOOL yes=TRUE;if(dark)dark(h,20,&yes,sizeof(yes));ShowWindow(h,SW_SHOW);
 if(elevated())dialog(L"Elevated window",L"Open normally for per-action UAC prompts. Automatic Claude launch is disabled in an elevated window.",false,true);
 MSG m;while(GetMessageW(&m,0,0,0)>0){if(m.message==WM_KEYDOWN&&m.wParam==VK_TAB){SetFocus(GetNextDlgTabItem(win,GetFocus(),GetKeyState(VK_SHIFT)<0));continue;}TranslateMessage(&m);DispatchMessageW(&m);}
 CoUninitialize();return 0;
}
