// Auto Clicker: clicks wherever the mouse is, and taps S then W on a schedule.
// Ctrl+Shift pauses it. Quit from the icon near the clock.
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shellapi.h>
#include <stdio.h>

// ---- Settings, in milliseconds ----
#define CLICK_EVERY    125    // 8 clicks a second
#define CLICK_HOLD     30
#define S_HOLD         250    // S goes first
#define W_HOLD         350    // then W straight after
#define KEY_EVERY      40000  // time from one S+W to the next
#define PAUSE_FOR      30000  // how long Ctrl+Shift pauses it
#define START_DELAY    5000   // time to get the mouse in place after opening
// -----------------------------------

#define SCAN_W 0x11  // key positions, which is what games read
#define SCAN_S 0x1F
#define WM_TRAY (WM_APP + 1)
#define CMD_QUIT 1

static NOTIFYICONDATAW tray;
static UINT taskbarCreated;
static FILE *dry;  // --dry-run file: writes what it would do and sends no input
static ULONGLONG started, idleUntil, nextClick, mouseUpAt, nextKeys, keyUpAt;
static BOOL userPaused, mouseIsDown;
static WORD heldKey;
static WCHAR state[64];

static void logLine(const char *s) {
    if (dry) { fprintf(dry, "%.2f %s\n", (GetTickCount64() - started) / 1000.0, s); fflush(dry); }
}

static void sendMouse(BOOL down) {
    mouseIsDown = down;
    logLine(down ? "click down" : "click up");
    if (dry) return;
    INPUT in = { .type = INPUT_MOUSE };
    // Send the button the system treats as the main one, for left-handed setups.
    BOOL swapped = GetSystemMetrics(SM_SWAPBUTTON);
    in.mi.dwFlags = down ? (swapped ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_LEFTDOWN)
                         : (swapped ? MOUSEEVENTF_RIGHTUP : MOUSEEVENTF_LEFTUP);
    SendInput(1, &in, sizeof in);
}

static void sendKey(WORD scan, BOOL down) {
    heldKey = down ? scan : 0;
    logLine(scan == SCAN_W ? (down ? "W down" : "W up") : (down ? "S down" : "S up"));
    if (dry) return;
    INPUT in = { .type = INPUT_KEYBOARD };
    in.ki.wScan = scan;
    in.ki.dwFlags = KEYEVENTF_SCANCODE | (down ? 0 : KEYEVENTF_KEYUP);
    SendInput(1, &in, sizeof in);
}

static void releaseAll(void) {
    if (mouseIsDown) sendMouse(FALSE);
    if (heldKey) sendKey(heldKey, FALSE);
}

static void show(const WCHAR *s) {
    if (!lstrcmpW(s, state)) return;
    lstrcpynW(state, s, 64);
    wsprintfW(tray.szTip, L"Auto Clicker: %s", s);
    tray.uFlags = NIF_TIP | NIF_SHOWTIP;
    Shell_NotifyIconW(NIM_MODIFY, &tray);
}

static BOOL hotkeyDown(ULONGLONG t) {
    if (dry) return t - started >= 10000 && t - started <= 10300;
    return (GetAsyncKeyState(VK_CONTROL) & 0x8000) && (GetAsyncKeyState(VK_SHIFT) & 0x8000);
}

static void tick(void) {
    ULONGLONG t = GetTickCount64();
    if (hotkeyDown(t)) {
        if (!userPaused) logLine("paused");
        userPaused = TRUE;
        idleUntil = t + PAUSE_FOR;
        releaseAll();
    }
    if (t < idleUntil) {
        WCHAR s[64];
        wsprintfW(s, userPaused ? L"Paused, back in %ds" : L"Starting in %ds", (int)((idleUntil - t + 999) / 1000));
        show(s);
        return;
    }
    if (userPaused) logLine("resumed");
    userPaused = FALSE;
    show(L"Running");

    if (mouseIsDown && t >= mouseUpAt) sendMouse(FALSE);
    if (!mouseIsDown && t >= nextClick) {
        sendMouse(TRUE);
        mouseUpAt = t + CLICK_HOLD;
        nextClick = nextClick + CLICK_EVERY > t ? nextClick + CLICK_EVERY : t + CLICK_EVERY;
    }

    if (heldKey) {
        if (t >= keyUpAt) {
            WORD was = heldKey;
            sendKey(was, FALSE);
            if (was == SCAN_S) { sendKey(SCAN_W, TRUE); keyUpAt = GetTickCount64() + W_HOLD; }
        }
    } else if (t >= nextKeys) {
        nextKeys = t + KEY_EVERY;
        sendKey(SCAN_S, TRUE);
        keyUpAt = GetTickCount64() + S_HOLD;
    }
}

static void addTrayIcon(void) {
    tray.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP | NIF_INFO;
    lstrcpyW(tray.szTip, L"Auto Clicker");
    lstrcpyW(tray.szInfoTitle, L"Auto Clicker starts in 5 seconds");
    lstrcpyW(tray.szInfo, L"Ctrl+Shift pauses it for 30 seconds. To quit, click its icon near the clock.");
    Shell_NotifyIconW(NIM_ADD, &tray);
}

static LRESULT CALLBACK proc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
    if (m == taskbarCreated && taskbarCreated) { addTrayIcon(); return 0; }
    switch (m) {
    case WM_TIMER:
        tick();
        return 0;
    case WM_TRAY:
        if (lp == WM_LBUTTONUP || lp == WM_RBUTTONUP) {
            // Our own clicks must not land on the menu, so opening it pauses too.
            userPaused = TRUE;
            idleUntil = GetTickCount64() + PAUSE_FOR;
            releaseAll();
            POINT p;
            GetCursorPos(&p);
            HMENU menu = CreatePopupMenu();
            AppendMenuW(menu, MF_GRAYED, 0, L"Ctrl+Shift pauses for 30 seconds");
            AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
            AppendMenuW(menu, MF_STRING, CMD_QUIT, L"Quit Auto Clicker");
            SetForegroundWindow(w);
            if (TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, p.x, p.y, 0, w, NULL) == CMD_QUIT) DestroyWindow(w);
            DestroyMenu(menu);
        }
        return 0;
    case WM_ENDSESSION:
        if (wp) releaseAll();
        return 0;
    case WM_DESTROY:
        releaseAll();
        Shell_NotifyIconW(NIM_DELETE, &tray);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(w, m, wp, lp);
}

int WINAPI WinMain(HINSTANCE inst, HINSTANCE prev, LPSTR args, int cmdShow) {
    (void)prev; (void)cmdShow;
    if (!strncmp(args, "--dry-run ", 10)) {
        dry = fopen(args + 10, "w");
        if (!dry) return 1;
    }
    if (!dry) {
        CreateMutexW(NULL, FALSE, L"AutoClickerRunning");  // the installer looks for this too
        if (GetLastError() == ERROR_ALREADY_EXISTS) return 0;
    }

    taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
    WNDCLASSW wc = { .lpfnWndProc = proc, .hInstance = inst, .lpszClassName = L"AutoClicker" };
    RegisterClassW(&wc);
    HWND w = CreateWindowW(L"AutoClicker", L"Auto Clicker", 0, 0, 0, 0, 0, NULL, NULL, inst, NULL);
    if (!w) return 1;

    tray.cbSize = sizeof tray;
    tray.hWnd = w;
    tray.uID = 1;
    tray.uCallbackMessage = WM_TRAY;
    tray.hIcon = LoadIconW(inst, MAKEINTRESOURCEW(1));
    addTrayIcon();

    started = GetTickCount64();
    idleUntil = started + START_DELAY;
    SetTimer(w, 1, 10, NULL);

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) DispatchMessageW(&msg);
    return 0;
}
