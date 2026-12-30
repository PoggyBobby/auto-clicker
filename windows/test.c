// Opens a window under the mouse and counts the real input Auto Clicker sends it.
// Start this, then the app. At 12s it presses Ctrl+Shift and checks that everything stops.
#include <windows.h>
#include <stdio.h>

static ULONGLONG begin, wDown, wHeld, sDown, sHeld, firstClick;
static int before, after;
static BOOL paused;

static LRESULT CALLBACK proc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
    ULONGLONG t = GetTickCount64();
    if (m == WM_LBUTTONDOWN || m == WM_LBUTTONDBLCLK) {
        if (!firstClick) firstClick = t;
        if (paused) after++; else before++;
    }
    if (m == WM_KEYDOWN && !(lp & (1 << 30))) { if (wp == 'W') wDown = t; if (wp == 'S') sDown = t; }
    if (m == WM_KEYUP) { if (wp == 'W') wHeld = t - wDown; if (wp == 'S') sHeld = t - sDown; }
    return DefWindowProcA(w, m, wp, lp);
}

static void ctrlShift(BOOL down) {
    INPUT in[2] = { { .type = INPUT_KEYBOARD }, { .type = INPUT_KEYBOARD } };
    in[0].ki.wVk = VK_CONTROL;
    in[1].ki.wVk = VK_SHIFT;
    in[0].ki.dwFlags = in[1].ki.dwFlags = down ? 0 : KEYEVENTF_KEYUP;
    SendInput(2, in, sizeof(INPUT));
}

int main(void) {
    WNDCLASSA wc = { .lpfnWndProc = proc, .hInstance = GetModuleHandleA(NULL), .lpszClassName = "Catcher" };
    RegisterClassA(&wc);
    HWND w = CreateWindowExA(WS_EX_TOPMOST, "Catcher", "Catcher", WS_POPUP | WS_VISIBLE, 100, 100, 400, 400, NULL, NULL, wc.hInstance, NULL);
    SetForegroundWindow(w);
    SetCursorPos(300, 300);
    begin = GetTickCount64();
    ULONGLONG pausedAt = 0;
    int step = 0;
    while (GetTickCount64() - begin < 20000) {
        ULONGLONG t = GetTickCount64() - begin;
        MSG msg;
        while (PeekMessageA(&msg, NULL, 0, 0, PM_REMOVE)) DispatchMessageA(&msg);
        if (step == 0 && t >= 12000) { ctrlShift(TRUE); pausedAt = GetTickCount64(); step = 1; }
        if (step == 1 && t >= 12300) { ctrlShift(FALSE); paused = TRUE; step = 2; }
        Sleep(2);
    }
    double rate = firstClick ? before / ((pausedAt - firstClick) / 1000.0) : 0;
    long long gap = (long long)(wDown - sDown - sHeld);  // S must come first, with W straight after
    printf("clicks %d, %.2f a second; S held %llums, then W %lldms later, held %llums; clicks after Ctrl+Shift %d\n", before, rate, sHeld, gap, wHeld, after);
    BOOL ok = rate > 7 && rate < 9 && sDown && wDown && sHeld > 200 && sHeld < 320 && wHeld > 300 && wHeld < 420 && gap >= 0 && gap < 60 && after == 0;
    puts(ok ? "PASS" : "FAIL");
    return !ok;
}
