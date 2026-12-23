@echo off
rem Builds "GoPad iPad Mode.exe" with the C# compiler that ships with Windows.
cd /d "%~dp0"
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /win32icon:icon.ico /r:System.Windows.Forms.dll /out:"..\GoPad iPad Mode.exe" iPadMode.cs
