@echo off
rem Builds "GoPad iPad Mode.exe" and "GoPad iPhone Mode.exe" with the C# compiler that ships with Windows.
cd /d "%~dp0"
set CSC="%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /win32icon:icon.ico /r:System.Windows.Forms.dll
%CSC% /out:"..\GoPad iPad Mode.exe" iPadMode.cs || exit /b 1
%CSC% /define:IPHONE /out:"..\GoPad iPhone Mode.exe" iPadMode.cs
