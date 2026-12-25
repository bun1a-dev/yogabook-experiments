@echo off
title YOGA DIAG 2
set R=X:\report
mkdir %R% 2>nul
echo [1] drive letters
for /L %%n in (0,1,9) do (
  echo select volume %%n> X:\a.txt
  echo assign>> X:\a.txt
  diskpart /s X:\a.txt >> %R%\dp.txt 2>&1
)
set D=
for %%d in (C D E F G H I J K L M N O P Q R S T U V W) do if exist %%d:\yogabook.id set D=%%d:
if defined D (rmdir /s /q %D%\report 2>nul & mkdir %D%\report)
echo report drive: %D%
call :save 1-start
echo [2] wpeinit in background
start "" /min cmd /c "wpeinit & echo done> X:\report\wpeinit_koniec.txt"
ping -n 20 127.0.0.1 >nul 2>&1
call :save 2-after20s
echo [3] device scan in background
start "" /min cmd /c "pnputil /scan-devices > X:\report\skan.txt 2>&1"
ping -n 25 127.0.0.1 >nul 2>&1
call :save 3-after45s
echo ===== DONE, report on: %D% =====
echo ===== try the touchscreen, then hold POWER for 15 s =====
goto :eof

:save
echo   saving %1
start "" /min cmd /c "pnputil /enum-devices /problem /ids /drivers > X:\report\%1-problems.txt 2>&1"
start "" /min cmd /c "pnputil /enum-devices /connected /ids /drivers > X:\report\%1-all.txt 2>&1"
start "" /min cmd /c "reg query HKLM\SYSTEM\CurrentControlSet\Enum\ACPI /s > X:\report\%1-acpi.txt 2>&1"
start "" /min cmd /c "copy /y X:\Windows\INF\setupapi.dev.log X:\report\%1-setupapi.log"
for /L %%i in (1,1,12) do for /L %%j in (1,1,20000) do rem
ping -n 9 127.0.0.1 >nul 2>&1
if defined D copy /y %R%\*.* %D%\report\ >nul 2>&1
goto :eof
