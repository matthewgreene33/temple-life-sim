/* "Monster Builder.exe": starts the bundled Python on monster_builder.py, from wherever the folder was unzipped.
   The console window stays open while the Builder runs; closing it stops the Builder. */
#include <windows.h>
#include <stdio.h>
#include <wchar.h>

int wmain(void) {
    wchar_t dir[MAX_PATH], cmd[3 * MAX_PATH];
    DWORD n = GetModuleFileNameW(NULL, dir, MAX_PATH);
    if (!n || n >= MAX_PATH) return 1;
    *wcsrchr(dir, L'\\') = 0;
    swprintf(cmd, 3 * MAX_PATH, L"\"%ls\\MonsterBuilder\\python\\python.exe\" \"%ls\\MonsterBuilder\\app\\monster_builder.py\"", dir, dir);
    SetConsoleTitleW(L"Temple Life Sim - Monster Builder");
    STARTUPINFOW si = { sizeof si };
    PROCESS_INFORMATION pi;
    DWORD code = 1;
    if (CreateProcessW(NULL, cmd, NULL, NULL, TRUE, 0, NULL, dir, &si, &pi)) {
        WaitForSingleObject(pi.hProcess, INFINITE);
        GetExitCodeProcess(pi.hProcess, &code);
    }
    if (code) {
        wprintf(L"\nThe Monster Builder stopped with an error. Unzip the whole folder before running it.\nPress Enter to close.");
        getwchar();
    }
    return (int)code;
}
