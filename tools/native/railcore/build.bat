@echo off
rem Builds the railcore prototype with Visual Studio's compiler, CMake and Ninja.
rem Output: .local\native_bin\railcore.dll (about three minutes the first time).
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
cd /d "%~dp0"
cmake -G Ninja -DCMAKE_BUILD_TYPE=Release -S . -B ..\..\..\.local\native\railcore-build
if errorlevel 1 exit /b 1
cmake --build ..\..\..\.local\native\railcore-build -j 6
exit /b %errorlevel%
