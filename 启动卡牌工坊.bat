@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
set "YX_ROOT=%~dp0"
set "YX_ORIGIN=https://github.com/JiahuiWangEve/yixing.git"
set "YX_GIT=%LOCALAPPDATA%\Yixing\workshop"
set "GIT_DIR="
set "GIT_WORK_TREE="
set "GIT_INDEX_FILE="
set "GIT_COMMON_DIR="
cd /d "%SystemRoot%\System32"
if not defined LOCALAPPDATA goto failed
py -3 -I -c "import sys; sys.exit(sys.version_info < (3,10))" >nul 2>nul
if not errorlevel 1 goto foundpy
python -I -c "import sys; sys.exit(sys.version_info < (3,10))" >nul 2>nul
if errorlevel 1 goto nopython
set "YX_PY=python"
goto source

:foundpy
set "YX_PY=py -3"

:source
if exist "%YX_ROOT%.git" goto start
if exist "%YX_ROOT%workshop\.local-only" goto archive
git --version >nul 2>nul
if errorlevel 1 goto archive
if exist "%YX_GIT%\.git" goto check
if exist "%YX_GIT%" goto occupied
if not exist "%LOCALAPPDATA%\Yixing" mkdir "%LOCALAPPDATA%\Yixing"
if not exist "%LOCALAPPDATA%\Yixing" goto failed
git -C "%LOCALAPPDATA%\Yixing" rev-parse --show-toplevel >nul 2>nul
if not errorlevel 1 goto occupied
echo 正在获取独立的卡牌工坊副本。首次使用可能需要在浏览器中登录 GitHub。
git -c http.lowSpeedLimit=100 -c http.lowSpeedTime=90 clone --single-branch --branch workshop --filter=blob:none --no-tags "%YX_ORIGIN%" "%YX_GIT%"
if errorlevel 1 goto network

:check
git -C "%YX_GIT%" remote get-url origin | findstr /i /x /l /c:"%YX_ORIGIN%" >nul
if errorlevel 1 goto occupied
git -C "%YX_GIT%" branch --show-current | findstr /x /l /c:"workshop" >nul
if errorlevel 1 goto occupied
set "YX_ROOT=%YX_GIT%\"
goto start

:archive
if not exist "%YX_ROOT%workshop\start.py" goto nogit
if not exist "%YX_ROOT%cards\official\cards.json" goto nogit
goto start

:start
if not exist "%YX_ROOT%workshop\start.py" goto incomplete
%YX_PY% -I "%YX_ROOT%workshop\start.py"
if errorlevel 1 goto failed
exit /b 0

:nopython
echo 需要 Python 3.10 或更新版本。请先从 https://www.python.org/downloads/windows/ 安装 Python，勾选 Add Python to PATH，再重新打开工坊。
goto failed
:nogit
echo 独立启动器需要 Git for Windows。请从 https://git-scm.com/download/win 安装后重新打开。
goto failed
:network
echo 获取工坊失败。请检查 GitHub 登录、仓库权限及网络，然后重试。
goto failed
:occupied
echo 下列目录已被占用或不是指定仓库的 workshop 分支。为保护现有文件，已停止。
echo "%YX_GIT%"
echo 请先检查目录内容，备份后将原目录移到别处，切勿直接删除本地修改。
goto failed
:incomplete
echo 当前目录缺少工坊文件。请把启动器放到独立的空文件夹中再运行。
:failed
echo 未能启动卡牌工坊。请查看上方提示。
pause
exit /b 1
