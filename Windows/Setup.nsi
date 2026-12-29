Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor /SOLID lzma
SetCompressorDictSize 16
!include "MUI2.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "${ART}\version.nsh"

; Only the test compiler defines QA. No runtime switch can redirect an installation.
!ifdef QA
    !define HOME "$LOCALAPPDATA\Temp\MikanSetup-${QA}"
    !define TARGET "${HOME}\Programs\Mikan"
    !define MENU "${HOME}\Menu"
    !define UNKEY "Software\Mikan.SetupQA.${QA}\Uninstall"
    !define AUTORUN "Software\Mikan.SetupQA.${QA}\Run"
    !define HANDLER "Software\Mikan.SetupQA.${QA}\Url"
    !define WINDOW "Mikan.SetupQA.${QA}"
    OutFile "${ART}\setup-qa\${QA}.exe"
!else
    !define TARGET "$LOCALAPPDATA\Programs\Mikan"
    !define MENU "$SMPROGRAMS\Mikan"
    !define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Mikan"
    !define AUTORUN "Software\Microsoft\Windows\CurrentVersion\Run"
    !define HANDLER "Software\Classes\mikan"
    !define WINDOW "Mikan.Windows.Prototype"
    OutFile "${PAYLOAD}\Mikan-Windows-${ARCH}-Setup.exe"
!endif

Name "Mikan ${MIKAN_VERSION} (${SUFFIX})"
BrandingText "Mikan  ·  ${MIKAN_VERSION}  ·  ${SUFFIX}"
InstallDir "${TARGET}"
VIProductVersion "${MIKAN_VERSION}.${MIKAN_BUILD}"
VIAddVersionKey /LANG=1033 "ProductName" "Mikan"
VIAddVersionKey /LANG=1033 "ProductVersion" "${MIKAN_VERSION}"
VIAddVersionKey /LANG=1033 "FileDescription" "Mikan setup (${SUFFIX})"
VIAddVersionKey /LANG=1033 "LegalCopyright" "Copyright (c) 2026 Mikan contributors"
VIAddVersionKey /LANG=1033 "FileVersion" "${MIKAN_VERSION}.${MIKAN_BUILD}"

!define MUI_ICON "${ART}\Mikan.ico"
!define MUI_UNICON "${ART}\Mikan.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${ART}\welcome.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${ART}\welcome.bmp"
!define MUI_WELCOMEPAGE_TITLE "$(Welcome)"
!define MUI_WELCOMEPAGE_TEXT "$(Details)"
!insertmacro MUI_PAGE_WELCOME
!define MUI_LICENSEPAGE_TEXT_TOP "$(Terms)"
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE BeforeCopy
!insertmacro MUI_PAGE_LICENSE "${PAYLOAD}\LICENSE.txt"
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "$(Ready)"
!define MUI_FINISHPAGE_TEXT "$(Where)"
!define MUI_FINISHPAGE_RUN "$INSTDIR\Mikan.exe"
!define MUI_FINISHPAGE_RUN_NOTCHECKED
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "$(Remove)"
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE un.BeforeRemove
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"
SetFont /LANG=${LANG_SIMPCHINESE} "Microsoft YaHei UI" 9
SetFont /LANG=${LANG_ENGLISH} "Segoe UI" 9

LangString Welcome ${LANG_ENGLISH} "Install or update Mikan"
LangString Welcome ${LANG_SIMPCHINESE} "安装或更新蜜柑"
LangString Details ${LANG_ENGLISH} "A little cat for your desktop.$\r$\n$\r$\nSetup installs Mikan ${MIKAN_VERSION} (${SUFFIX}) for your account. Your cats, preferences and reminders stay in place.$\r$\n$\r$\nQuit Mikan from the notification area before updating.$\r$\n$\r$\n%LOCALAPPDATA%\Programs\Mikan"
LangString Details ${LANG_SIMPCHINESE} "给桌面添一只小猫。$\r$\n$\r$\n蜜柑 ${MIKAN_VERSION}（${SUFFIX}）只为当前用户安装。更新会保留已有的猫咪、偏好和提醒。$\r$\n$\r$\n如果蜜柑正在运行，请先从任务栏托盘退出。$\r$\n$\r$\n安装位置$\r$\n%LOCALAPPDATA%\Programs\Mikan"
LangString Terms ${LANG_ENGLISH} "For noncommercial use. Keep the copyright and license notices."
LangString Terms ${LANG_SIMPCHINESE} "仅限非商业使用。修改、分享时请保留版权和许可声明。"
LangString Ready ${LANG_ENGLISH} "Mikan is ready"
LangString Ready ${LANG_SIMPCHINESE} "蜜柑准备好了"
LangString Where ${LANG_ENGLISH} "Open Mikan from Start. Right-click the cat in the notification area to choose a cat, adjust interactions or set a reminder."
LangString Where ${LANG_SIMPCHINESE} "在开始菜单里打开 Mikan。右键点击任务栏托盘里的猫咪图标，就可以换猫、调整互动或创建提醒。"
LangString Remove ${LANG_ENGLISH} "Remove Mikan for this account? Your cats, reminders and preferences will stay on this PC."
LangString Remove ${LANG_SIMPCHINESE} "要卸载当前用户的蜜柑吗？猫咪、提醒和偏好会保留在这台电脑上。"
LangString Busy ${LANG_ENGLISH} "Quit Mikan from the notification area and choose Retry."
LangString Busy ${LANG_SIMPCHINESE} "请从任务栏托盘退出蜜柑，再点「重试」。"
LangString Unsupported ${LANG_ENGLISH} "Choose the Windows 11 installer for your processor (ARM64 or x64)."
LangString Unsupported ${LANG_SIMPCHINESE} "请选择与电脑处理器匹配的 Windows 11 安装包（ARM64 或 x64）。"
LangString Conflict ${LANG_ENGLISH} "Setup cannot verify this Mikan installation. No files were replaced."
LangString Conflict ${LANG_SIMPCHINESE} "无法确认这个目录属于已安装的蜜柑，未替换任何文件。"
LangString Failed ${LANG_ENGLISH} "Setup failed at step $4 ($3). Quit Mikan and run setup again."
LangString Failed ${LANG_SIMPCHINESE} "安装在第 $4 步中止（$3）。请先退出蜜柑后重试。"

!macro EnsureClosed
    retry:
    FindWindow $0 "${WINDOW}"
    StrCmp $0 0 done
    MessageBox MB_RETRYCANCEL|MB_ICONINFORMATION "$(Busy)" /SD IDCANCEL IDRETRY retry
    SetErrorLevel 1
    Abort
    done:
!macroend

Function .onInit
    SetShellVarContext current
    SetRegView 64
    StrCpy $INSTDIR "${TARGET}"
    ${IfNot} ${AtLeastWin10}
        Goto unsupported
    ${EndIf}
!if "${ARCH}" == "arm64"
    ${IfNot} ${IsNativeARM64}
        Goto unsupported
    ${EndIf}
!else
    ${IfNot} ${IsNativeAMD64}
    ${AndIfNot} ${IsNativeARM64}
        Goto unsupported
    ${EndIf}
!endif
    ; Never take over a nonempty directory or another app's uninstall entry.
    ReadRegStr $0 HKCU "${UNKEY}" "InstallLocation"
    StrCmp $0 "$INSTDIR" verify_owner
    StrCmp $0 "" 0 conflict
    ReadRegStr $0 HKCU "${UNKEY}" "UninstallString"
    StrCmp $0 "" 0 conflict
    IfFileExists "$INSTDIR\*.*" 0 ready
    System::Call 'shlwapi::PathIsDirectoryEmptyW(w "$INSTDIR") i.r0'
    StrCmp $0 1 ready conflict
    verify_owner:
    ReadRegStr $0 HKCU "${UNKEY}" "UninstallString"
    StrCmp $0 '"$INSTDIR\Uninstall.exe"' ready
    conflict:
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(Conflict)" /SD IDOK
    SetErrorLevel 2
    Abort
    unsupported:
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(Unsupported)" /SD IDOK
    SetErrorLevel 3
    Abort
    ready:
FunctionEnd

Function BeforeCopy
    !insertmacro EnsureClosed
FunctionEnd

; Stage the complete payload first. Replace the application last so an
; interrupted extraction never truncates the running version of Mikan.exe.
!macro InstallFile file
    StrCpy $3 "${file}"
    System::Call 'kernel32::MoveFileExW(w "$PLUGINSDIR\package\${file}", w "$INSTDIR\${file}", i 11) i.r0'
    StrCmp $0 0 failed
!macroend
Section "Mikan"
    Call BeforeCopy
    ; A missing registry value or window is normal for a fresh installation.
    ; NSIS keeps the error flag across functions. Check each write separately.
    ClearErrors
    StrCpy $4 10
    StrCpy $3 "Mikan.exe"
    InitPluginsDir
    SetOutPath "$PLUGINSDIR\package"
    File "/oname=Mikan.exe" "${PAYLOAD}\Mikan-${SUFFIX}.exe"
    File "${PAYLOAD}\LICENSE.txt"
    File "${PAYLOAD}\ThirdPartyNotices.txt"
    File "${PAYLOAD}\Readme.txt"
    File "${PAYLOAD}\mikan_mcp.py"
    IfErrors failed
    StrCpy $4 11
    StrCpy $3 "Uninstall.exe"
    WriteUninstaller "$PLUGINSDIR\package\Uninstall.exe"
    IfErrors failed
    StrCpy $4 12
    StrCpy $3 "$INSTDIR"
    SetOutPath "$INSTDIR"
    IfErrors failed
    StrCpy $4 13
    !insertmacro InstallFile "LICENSE.txt"
    !insertmacro InstallFile "ThirdPartyNotices.txt"
    !insertmacro InstallFile "Readme.txt"
    !insertmacro InstallFile "mikan_mcp.py"
    !insertmacro InstallFile "Uninstall.exe"
    !insertmacro InstallFile "Mikan.exe"
    StrCpy $4 14
    StrCpy $3 "Mikan.lnk"
    ClearErrors
    CreateDirectory "${MENU}"
    CreateShortcut "${MENU}\Mikan.lnk" "$INSTDIR\Mikan.exe"
    IfErrors failed
    StrCpy $4 15
    StrCpy $3 "HKCU"
    WriteRegStr HKCU "${UNKEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
    WriteRegStr HKCU "${UNKEY}" "DisplayName" "Mikan (${SUFFIX})"
    WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "${MIKAN_VERSION}"
    WriteRegStr HKCU "${UNKEY}" "Publisher" "Mikan contributors"
    WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\Mikan.exe"
    WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
    WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
    IfErrors failed
    Goto done
    failed:
    MessageBox MB_OK|MB_ICONSTOP "$(Failed)" /SD IDOK
    SetErrorLevel $4
    Abort
    done:
SectionEnd

Function un.onInit
    SetShellVarContext current
    SetRegView 64
    StrCmp $INSTDIR "${TARGET}" 0 conflict
    ReadRegStr $0 HKCU "${UNKEY}" "InstallLocation"
    StrCmp $INSTDIR $0 0 conflict
    ReadRegStr $0 HKCU "${UNKEY}" "UninstallString"
    StrCmp $0 '"$INSTDIR\Uninstall.exe"' done
    conflict:
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(Conflict)" /SD IDOK
    SetErrorLevel 2
    Abort
    done:
FunctionEnd
Function un.BeforeRemove
    !insertmacro EnsureClosed
FunctionEnd

Section "Uninstall"
    Call un.BeforeRemove
    ClearErrors
    Delete "$INSTDIR\Mikan.exe"
    IfErrors 0 removed
    MessageBox MB_OK|MB_ICONSTOP "$(Busy)" /SD IDOK
    SetErrorLevel 1
    Abort
    removed:
    ReadRegStr $0 HKCU "${AUTORUN}" "Mikan"
    StrCmp $0 '"$INSTDIR\Mikan.exe"' 0 +2
    DeleteRegValue HKCU "${AUTORUN}" "Mikan"
    ReadRegStr $0 HKCU "${HANDLER}\shell\open\command" ""
    StrCmp $0 '"$INSTDIR\Mikan.exe" --url "%1"' 0 +2
    DeleteRegKey HKCU "${HANDLER}"
    DeleteRegKey HKCU "${UNKEY}"
    Delete "${MENU}\Mikan.lnk"
    RMDir "${MENU}"
    Delete "$INSTDIR\LICENSE.txt"
    Delete "$INSTDIR\ThirdPartyNotices.txt"
    Delete "$INSTDIR\Readme.txt"
    Delete "$INSTDIR\mikan_mcp.py"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"
SectionEnd
