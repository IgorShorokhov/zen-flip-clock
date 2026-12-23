!define APPNAME "ZenFlip"
!define COMPANY "ZenFlip"
!define VERSION "1.3.0"

Name "${APPNAME} ${VERSION}"
OutFile "ZenFlip-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\${APPNAME}"
RequestExecutionLevel user
Unicode true
Icon "..\..\app\resources\zenflip.ico"
UninstallIcon "..\..\app\resources\zenflip.ico"

Page directory
Page instfiles
UninstPage uninstConfirm
UninstPage instfiles

Section "Install"
  SetOutPath "$INSTDIR"
  File /r "..\..\dist\ZenFlip\*.*"
  CreateShortCut "$DESKTOP\${APPNAME}.lnk" "$INSTDIR\ZenFlip.exe"
  CreateDirectory "$SMPROGRAMS\${APPNAME}"
  CreateShortCut "$SMPROGRAMS\${APPNAME}\${APPNAME}.lnk" "$INSTDIR\ZenFlip.exe"
  CreateShortCut "$SMPROGRAMS\${APPNAME}\Uninstall.lnk" "$INSTDIR\Uninstall.exe"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\${APPNAME}.lnk"
  Delete "$SMPROGRAMS\${APPNAME}\*.*"
  RMDir "$SMPROGRAMS\${APPNAME}"
  RMDir /r "$INSTDIR"
SectionEnd
