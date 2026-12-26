@echo off
rem --- 'rebuild.bat'
rem Rebuilds the IPL-ROM images with 'compile.bat' (in asm_iplrom\compile)
rem and publishes the products with 'publish.bat' (in hex_iplrom).
rem Like 'compile.bat', this script assumes the tree is in the 1chipMSX
rem state (see '1_swap.cmd').

cd asm_iplrom\compile
rem 'compile.bat' ends with 'pause' and 'exit', so it runs in a child
rem process with stdin closed: the pause returns at once and the exit
rem ends only the child. (The '--cleanup' mode cannot be used here: it
rem deletes the build products at the end.)
cmd /c compile.bat <nul
cd ..\..\hex_iplrom
call publish.bat
cd ..
