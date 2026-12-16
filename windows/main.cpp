// Tarn for Windows: one window around the Tarn page, drawn by the WebView2 engine that ships with Windows 10 and 11.
// The page, its fonts and the small loader library all live inside this program. The internet is used only for the Update button.
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <dwmapi.h>
#include <string>
#include <shellapi.h>
#include "WebView2.h"
#include "build.h" // TARN_BUILD, TARN_SHELL and TARN_HOME, written by build.sh
extern "C" const IID IID_ICoreWebView2ContainsFullScreenElementChangedEventHandler = { 0xe45d98b1, 0xafef, 0x45be, { 0x8b, 0xaf, 0x6c, 0x77, 0x28, 0x86, 0x7f, 0x73 } };
extern "C" const IID IID_ICoreWebView2CreateCoreWebView2ControllerCompletedHandler = { 0x6c4819f3, 0xc9b7, 0x4260, { 0x81, 0x27, 0xc9, 0xf5, 0xbd, 0xe7, 0xf6, 0x8c } };
extern "C" const IID IID_ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler = { 0x4e8a3389, 0xc9d8, 0x4bd2, { 0xb6, 0xb5, 0x12, 0x4f, 0xee, 0x6c, 0xc1, 0x4d } };
extern "C" const IID IID_ICoreWebView2WebMessageReceivedEventHandler = { 0x57213f19, 0x00e6, 0x49fa, { 0x8e, 0x07, 0x89, 0x8e, 0xa0, 0x1e, 0xcb, 0xd2 } };
extern "C" const IID IID_ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler = { 0xb99369f3, 0x9b11, 0x47b5, { 0xbc, 0x6f, 0x8e, 0x78, 0x95, 0xfc, 0xea, 0x17 } };
extern "C" const IID IID_ICoreWebView2WebResourceRequestedEventHandler = { 0xab00b74c, 0x15f1, 0x4646, { 0x80, 0xe8, 0xe7, 0x63, 0x41, 0xd2, 0x5d, 0x71 } };

static HWND win; static ICoreWebView2Controller *ctl; static ICoreWebView2 *web; static ICoreWebView2Environment *env;
static WINDOWPLACEMENT before = { sizeof(before) }; static bool full;
static std::wstring home;

// A callback object for any of WebView2's one-method handler interfaces.
template <class I, class A, class B, class F> struct Handler : I {
    LONG refs = 1; const IID &iid; F f; Handler(const IID &iid, F f) : iid(iid), f(f) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void **out) override {
        if (id == IID_IUnknown || id == iid) { *out = this; AddRef(); return S_OK; }
        *out = nullptr; return E_NOINTERFACE; }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override { LONG r = InterlockedDecrement(&refs); if (!r) delete this; return r; }
    HRESULT STDMETHODCALLTYPE Invoke(A a, B b) override { return f(a, b); }
};
template <class I, class A, class B, class F> static I *on(const IID &iid, F f) { return new Handler<I, A, B, F>(iid, f); }

static const void *part(int id, DWORD &size) { HRSRC r = FindResourceW(nullptr, MAKEINTRESOURCEW(id), RT_RCDATA); size = r ? SizeofResource(nullptr, r) : 0; return r ? LockResource(LoadResource(nullptr, r)) : nullptr; }
// Updates. A newer copy of the page is kept in the update folder; one that never finishes starting is thrown away.
static std::string fresh; // the updated page, when one is in use
static std::string slurp(const wchar_t *name) { std::string s; HANDLE f = CreateFileW((home + L"\\update\\" + name).c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr); if (f == INVALID_HANDLE_VALUE) return s;
    char b[16384]; DWORD n; while (ReadFile(f, b, sizeof(b), &n, nullptr) && n) s.append(b, n); CloseHandle(f); return s; }
static bool spill(const wchar_t *name, const std::string &s) { std::wstring to = home + L"\\update\\" + name, part = to + L".part"; HANDLE f = CreateFileW(part.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr); if (f == INVALID_HANDLE_VALUE) return false;
    DWORD n = 0; bool ok = WriteFile(f, s.data(), (DWORD)s.size(), &n, nullptr) && n == s.size() && FlushFileBuffers(f); CloseHandle(f); return ok && MoveFileExW(part.c_str(), to.c_str(), MOVEFILE_REPLACE_EXISTING); }
static void forget(const wchar_t *name) { DeleteFileW((home + L"\\update\\" + name).c_str()); }
static void start(bool show) {
    KillTimer(win, 7); std::string state = slurp(L"state"); fresh.clear();
    if (atoi(slurp(L"build").c_str()) > TARN_BUILD && (state == "new" || state == "good")) fresh = slurp(L"page.html");
    if (fresh.empty()) { forget(L"page.html"); forget(L"build"); forget(L"state"); }
    else if (state == "new") { spill(L"state", "trying"); SetTimer(win, 7, 25000, nullptr); }
    if (show) web->Navigate(L"https://tarn.local/index.html");
}
static void heard(const std::wstring &m) { // "ready 12", "open https://...", or "install 13" and the page on the lines after
    size_t sp = m.find(L' '), nl = m.find(L'\n'); if (sp == std::wstring::npos) return; std::wstring what = m.substr(0, sp), arg = m.substr(sp + 1, nl == std::wstring::npos ? nl : nl - sp - 1);
    if (what == L"ready") { int b = _wtoi(arg.c_str()); if (!fresh.empty() && slurp(L"state") == "trying" && atoi(slurp(L"build").c_str()) == b) spill(L"state", "good"); KillTimer(win, 7); spill(L"alive", std::to_string(b)); }
    else if (what == L"open" && !arg.compare(0, 19, L"https://github.com/")) ShellExecuteW(win, L"open", arg.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    else if (what == L"install" && nl != std::wstring::npos && _wtoi(arg.c_str()) > TARN_BUILD) { const wchar_t *p = m.c_str() + nl + 1; int n = WideCharToMultiByte(CP_UTF8, 0, p, (int)(m.size() - nl - 1), nullptr, 0, nullptr, nullptr); if (n < 1000) return;
        std::string page(n, 0); WideCharToMultiByte(CP_UTF8, 0, p, (int)(m.size() - nl - 1), &page[0], n, nullptr, nullptr); forget(L"state");
        if (spill(L"page.html", page) && spill(L"build", std::to_string(_wtoi(arg.c_str()))) && spill(L"state", "new")) start(true); }
}
static void fit() { if (ctl) { RECT r; GetClientRect(win, &r); ctl->put_Bounds(r); } }
static void sorry(const wchar_t *t) { MessageBoxW(win, t, L"Tarn", MB_ICONINFORMATION); }

static void screen(bool on) {
    if (on == full) return; full = on; LONG style = GetWindowLongW(win, GWL_STYLE);
    if (on) { MONITORINFO m = { sizeof(m) }; GetWindowPlacement(win, &before); GetMonitorInfoW(MonitorFromWindow(win, MONITOR_DEFAULTTONEAREST), &m);
        SetWindowLongW(win, GWL_STYLE, style & ~WS_OVERLAPPEDWINDOW);
        SetWindowPos(win, HWND_TOP, m.rcMonitor.left, m.rcMonitor.top, m.rcMonitor.right - m.rcMonitor.left, m.rcMonitor.bottom - m.rcMonitor.top, SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
        SetThreadExecutionState(ES_CONTINUOUS | ES_DISPLAY_REQUIRED);
    } else { SetWindowLongW(win, GWL_STYLE, style | WS_OVERLAPPEDWINDOW); SetWindowPlacement(win, &before);
        SetWindowPos(win, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED); SetThreadExecutionState(ES_CONTINUOUS); }
}

static HRESULT serve(ICoreWebView2WebResourceRequestedEventArgs *a) {
    ICoreWebView2WebResourceRequest *q = nullptr; LPWSTR uri = nullptr; a->get_Request(&q); if (!q) return S_OK; q->get_Uri(&uri); std::wstring u = uri ? uri : L""; CoTaskMemFree(uri); q->Release();
    size_t cut = u.find_first_of(L"?#"); if (cut != std::wstring::npos) u.resize(cut);
    auto ends = [&](const wchar_t *e) { size_t n = wcslen(e); return u.size() >= n && u.compare(u.size() - n, n, e) == 0; };
    int id = 0; const wchar_t *type = L"Content-Type: text/html; charset=utf-8";
    if (ends(L"tarn.local/") || ends(L"/index.html")) id = 101; else if (ends(L"/fonts.css")) { id = 102; type = L"Content-Type: text/css"; }
    else if (ends(L"/fonts/commissioner.woff2")) { id = 103; type = L"Content-Type: font/woff2"; } else if (ends(L"/fonts/roboto-flex.woff2")) { id = 104; type = L"Content-Type: font/woff2"; }
    DWORD size = 0; const void *data = id ? part(id, size) : nullptr; if (id == 101 && !fresh.empty()) { data = fresh.data(); size = (DWORD)fresh.size(); } IStream *body = data ? SHCreateMemStream((const BYTE *)data, size) : nullptr; ICoreWebView2WebResourceResponse *res = nullptr;
    env->CreateWebResourceResponse(body, body ? 200 : 404, body ? L"OK" : L"Not Found", (std::wstring(type) + L"\r\nCache-Control: no-store").c_str(), &res); if (res) { a->put_Response(res); res->Release(); } if (body) body->Release(); return S_OK;
}

static HRESULT ready(HRESULT hr, ICoreWebView2Controller *c) {
    if (FAILED(hr) || !c) { sorry(L"Tarn could not open its view. Please restart Windows and try again."); PostQuitMessage(1); return S_OK; }
    ctl = c; ctl->AddRef(); ctl->get_CoreWebView2(&web); ICoreWebView2Settings *s = nullptr; web->get_Settings(&s);
    if (s) { s->put_AreDevToolsEnabled(FALSE); s->put_AreDefaultContextMenusEnabled(FALSE); s->put_IsStatusBarEnabled(FALSE); s->Release(); }
    EventRegistrationToken t;
    web->AddWebResourceRequestedFilter(L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL);
    web->add_WebResourceRequested(on<ICoreWebView2WebResourceRequestedEventHandler, ICoreWebView2 *, ICoreWebView2WebResourceRequestedEventArgs *>(IID_ICoreWebView2WebResourceRequestedEventHandler, [](ICoreWebView2 *, ICoreWebView2WebResourceRequestedEventArgs *a) {
        ICoreWebView2WebResourceRequest *q = nullptr; LPWSTR uri = nullptr; a->get_Request(&q); if (q) { q->get_Uri(&uri); q->Release(); } bool own = uri && !wcsncmp(uri, L"http", 4) && !(TARN_HOME[0] && !wcsncmp(uri, TARN_HOME, wcslen(TARN_HOME))); CoTaskMemFree(uri); return own ? serve(a) : S_OK; }), &t);
    web->add_ContainsFullScreenElementChanged(on<ICoreWebView2ContainsFullScreenElementChangedEventHandler, ICoreWebView2 *, IUnknown *>(IID_ICoreWebView2ContainsFullScreenElementChangedEventHandler, [](ICoreWebView2 *w, IUnknown *) { BOOL f = FALSE; w->get_ContainsFullScreenElement(&f); screen(f); return S_OK; }), &t);
    web->add_WebMessageReceived(on<ICoreWebView2WebMessageReceivedEventHandler, ICoreWebView2 *, ICoreWebView2WebMessageReceivedEventArgs *>(IID_ICoreWebView2WebMessageReceivedEventHandler, [](ICoreWebView2 *, ICoreWebView2WebMessageReceivedEventArgs *a) {
        LPWSTR from = nullptr, m = nullptr; a->get_Source(&from); bool ours = from && !wcsncmp(from, L"https://tarn.local/", 19); CoTaskMemFree(from); if (ours && SUCCEEDED(a->TryGetWebMessageAsString(&m)) && m) { heard(m); CoTaskMemFree(m); } return S_OK; }), &t);
    web->AddScriptToExecuteOnDocumentCreated((std::wstring(L"window.TarnShell={shell:()=>") + std::to_wstring(TARN_SHELL) + L",ready:b=>chrome.webview.postMessage('ready '+b),open:u=>chrome.webview.postMessage('open '+u),install:(b,p)=>chrome.webview.postMessage('install '+b+'\\n'+p)}").c_str(),
        on<ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, HRESULT, LPCWSTR>(IID_ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler, [](HRESULT, LPCWSTR) { start(true); return S_OK; }));
    fit(); ctl->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC); return S_OK;
}

static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    switch (m) {
    case WM_SIZE: fit(); return 0;
    case WM_TIMER: if (w == 7) { KillTimer(h, 7); if (slurp(L"state") == "trying") start(true); } return 0;
    case WM_MOVE: if (ctl) ctl->NotifyParentWindowPositionChanged(); return 0;
    case WM_SETFOCUS: if (ctl) ctl->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC); return 0;
    case WM_GETMINMAXINFO: ((MINMAXINFO *)l)->ptMinTrackSize = { 400, 560 }; return 0;
    case WM_DPICHANGED: { RECT *r = (RECT *)l; SetWindowPos(h, nullptr, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE); return 0; }
    case WM_CLOSE: { WINDOWPLACEMENT p = full ? before : WINDOWPLACEMENT{ sizeof(p) }; if (!full) GetWindowPlacement(h, &p);
        HANDLE f = CreateFileW((home + L"\\window.bin").c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr); DWORD n; if (f != INVALID_HANDLE_VALUE) { WriteFile(f, &p, sizeof(p), &n, nullptr); CloseHandle(f); }
        if (ctl) ctl->Close(); DestroyWindow(h); return 0; }
    case WM_DESTROY: PostQuitMessage(0); return 0; }
    return DefWindowProcW(h, m, w, l);
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE, PWSTR, int show) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2); CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    PWSTR base = nullptr; SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &base); home = std::wstring(base ? base : L".") + L"\\Tarn"; CoTaskMemFree(base); CreateDirectoryW(home.c_str(), nullptr); CreateDirectoryW((home + L"\\update").c_str(), nullptr);
    // Journeys keep time and the sound carries on while the window is hidden or minimised.
    SetEnvironmentVariableW(L"WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS", L"--disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows --autoplay-policy=no-user-gesture-required");
    HICON icon = LoadIconW(inst, MAKEINTRESOURCEW(1)); WNDCLASSEXW k = { sizeof(k) }; k.lpfnWndProc = proc; k.hInstance = inst; k.hIcon = k.hIconSm = icon; k.hCursor = LoadCursorW(nullptr, IDC_ARROW); k.hbrBackground = CreateSolidBrush(RGB(7, 53, 62)); k.lpszClassName = L"Tarn"; RegisterClassExW(&k);
    UINT dpi = GetDpiForSystem(); win = CreateWindowExW(0, L"Tarn", L"Tarn", WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, MulDiv(1440, dpi, 96), MulDiv(900, dpi, 96), nullptr, nullptr, inst, nullptr);
    BOOL dark = TRUE; DwmSetWindowAttribute(win, 20, &dark, sizeof(dark));
    HANDLE f = CreateFileW((home + L"\\window.bin").c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr); WINDOWPLACEMENT p = { sizeof(p) }; DWORD n = 0;
    if (f != INVALID_HANDLE_VALUE) { ReadFile(f, &p, sizeof(p), &n, nullptr); CloseHandle(f); } if (n == sizeof(p) && p.length == sizeof(p)) { if (p.showCmd == SW_SHOWMINIMIZED) p.showCmd = SW_SHOWNORMAL; SetWindowPlacement(win, &p); } else ShowWindow(win, show);
    UpdateWindow(win);
    std::wstring dll = home + L"\\WebView2Loader.dll"; DWORD size; const void *d = part(105, size); HANDLE o = CreateFileW(dll.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr); if (o != INVALID_HANDLE_VALUE) { WriteFile(o, d, size, &n, nullptr); CloseHandle(o); }
    typedef HRESULT(STDAPICALLTYPE * Create)(PCWSTR, PCWSTR, ICoreWebView2EnvironmentOptions *, ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler *);
    HMODULE lib = LoadLibraryW(dll.c_str()); Create create = lib ? (Create)(void *)GetProcAddress(lib, "CreateCoreWebView2EnvironmentWithOptions") : nullptr;
    HRESULT hr = create ? create(nullptr, (home + L"\\data").c_str(), nullptr, on<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, HRESULT, ICoreWebView2Environment *>(IID_ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, [](HRESULT r, ICoreWebView2Environment *e) {
        if (FAILED(r) || !e) { sorry(L"Tarn needs Microsoft's WebView2 runtime, which comes with Windows 11 and most Windows 10 computers. Please install \"WebView2 Runtime\" from Microsoft, then open Tarn again."); PostQuitMessage(1); return S_OK; }
        env = e; env->AddRef(); return (HRESULT)env->CreateCoreWebView2Controller(win, on<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, HRESULT, ICoreWebView2Controller *>(IID_ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, ready)); })) : E_FAIL;
    if (FAILED(hr)) { sorry(L"Tarn needs Microsoft's WebView2 runtime, which comes with Windows 11 and most Windows 10 computers. Please install \"WebView2 Runtime\" from Microsoft, then open Tarn again."); return 1; }
    MSG msg; while (GetMessageW(&msg, nullptr, 0, 0) > 0) { TranslateMessage(&msg); DispatchMessageW(&msg); } CoUninitialize(); return 0;
}
