@echo off
rem --- 'publish.bat'
rem Copies the IPL-ROM build products in this folder to the places that
rem consume them:
rem   iplrom_304k.v   -> src\peripheral\ (the preloader, read by Quartus)
rem   iplrom_304k.hex -> esemsx3\       (read by the .cof conversion step)
rem Both hex variants are copied (the active one and its parked twin), and
rem '1_swap.cmd' swaps the esemsx3 copy together with the EPBIOS hex, so
rem this script can be run at any time and leaves both targets up to date.

if not exist iplrom_304k.v goto err_msg
if not exist iplrom_304k.hex goto err_msg

copy iplrom_304k.v ..\..\iplrom_304k.v >nul
copy iplrom_304k.hex ..\..\..\..\iplrom_304k.hex >nul
copy iplrom_304k.hex.backslash.* ..\..\..\..\ >nul
echo Published 'iplrom_304k.v' and 'iplrom_304k.hex'.
goto quit

:err_msg
echo Build products not found - run 'compile.bat' first!

:quit
