@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
title Windows 电脑体检与安全优化

rem Conservative checks and optimizations only; no registry cleaners or startup deletion.
set "REPORT=%USERPROFILE%\Desktop\电脑体检报告_%COMPUTERNAME%.txt"
set "TMPPS=%TEMP%\pc_health_%RANDOM%_%RANDOM%.ps1"

fltmc >nul 2>&1
if errorlevel 1 (set "ISADMIN=0") else set "ISADMIN=1"

>"%REPORT%" echo Windows 电脑体检报告
>>"%REPORT%" echo 电脑：%COMPUTERNAME%  用户：%USERNAME%  时间：%DATE% %TIME%
>>"%REPORT%" echo 管理员权限：%ISADMIN%
>>"%REPORT%" echo ============================================================

call :section "CPU"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,@{N='LoadPercentage';E={$_.LoadPercentage.ToString()+'%%'}} | Format-List" >>"%REPORT%" 2>&1

call :section "内存"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$os=Get-CimInstance Win32_OperatingSystem; $total=[math]::Round($os.TotalVisibleMemorySize/1MB,2); $free=[math]::Round($os.FreePhysicalMemory/1MB,2); [pscustomobject]@{'总内存(GB)'=$total;'可用内存(GB)'=$free;'使用率(%%)'=[math]::Round((1-$free/$total)*100,1)} | Format-List" >>"%REPORT%" 2>&1

call :section "C盘空间"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$d=Get-CimInstance Win32_LogicalDisk | Where-Object DeviceID -eq 'C:'; [pscustomobject]@{'总空间(GB)'=[math]::Round($d.Size/1GB,2);'可用空间(GB)'=[math]::Round($d.FreeSpace/1GB,2);'可用比例(%%)'=[math]::Round($d.FreeSpace/$d.Size*100,1)} | Format-List" >>"%REPORT%" 2>&1

call :section "网络"
>>"%REPORT%" echo [IP 配置]
ipconfig /all >>"%REPORT%" 2>&1
>>"%REPORT%" echo [默认网关连通性]
powershell -NoProfile -ExecutionPolicy Bypass -Command "$g=(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop; if($g){Test-Connection $g -Count 2 | Select-Object Address,ResponseTime,Status | Format-Table -AutoSize}else{'未找到 IPv4 默认网关'}" >>"%REPORT%" 2>&1
>>"%REPORT%" echo [DNS 与互联网 HTTPS]
nslookup www.microsoft.com >>"%REPORT%" 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{$r=Invoke-WebRequest 'https://www.microsoft.com' -Method Head -TimeoutSec 10 -UseBasicParsing; 'HTTPS 状态：'+[int]$r.StatusCode}catch{'HTTPS 检查失败：'+$_.Exception.Message}" >>"%REPORT%" 2>&1

call :section "启动项（仅检查，不自动删除）"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_StartupCommand | Sort-Object Name | Select-Object Name,Command,Location,User | Format-Table -Wrap -AutoSize" >>"%REPORT%" 2>&1

call :section "Windows Defender 防火墙"
netsh advfirewall show allprofiles state >>"%REPORT%" 2>&1

call :section "Windows Defender 状态"
powershell -NoProfile -ExecutionPolicy Bypass -Command "if(Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue){Get-MpComputerStatus | Select-Object AntivirusEnabled,RealTimeProtectionEnabled,AntivirusSignatureLastUpdated,QuickScanAge | Format-List}else{'未检测到 Windows Defender（可能使用第三方杀毒软件）'}" >>"%REPORT%" 2>&1

echo.
echo 体检完成。报告已保存到：
echo %REPORT%
echo.
choice /C YN /N /M "是否执行安全优化？[Y/N] "
if errorlevel 2 goto :done

echo [1/4] 刷新 DNS 缓存...
ipconfig /flushdns
echo [2/4] 清理当前用户 7 天前的临时文件（占用中的文件会跳过）...
>"%TMPPS%" echo $limit=(Get-Date).AddDays(-7)
>>"%TMPPS%" echo Get-ChildItem -LiteralPath $env:TEMP -Force -ErrorAction SilentlyContinue ^| Where-Object {$_.LastWriteTime -lt $limit} ^| Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMPPS%"
del /q "%TMPPS%" >nul 2>&1

echo [3/4] 检查并启用防火墙...
if "%ISADMIN%"=="1" (
  netsh advfirewall set allprofiles state on
) else (
  echo 跳过：启用防火墙需要管理员权限。请右键本文件并选择“以管理员身份运行”。
)

echo [4/4] 启动 Microsoft Defender 快速扫描（如可用）...
powershell -NoProfile -ExecutionPolicy Bypass -Command "if(Get-Command Start-MpScan -ErrorAction SilentlyContinue){try{Start-MpScan -ScanType QuickScan; '已提交快速扫描'}catch{'无法启动扫描：'+$_.Exception.Message}}else{'跳过：未检测到 Microsoft Defender'}"
echo.
echo 安全优化完成。脚本未修改启动项、服务、注册表或驱动程序。
:done
echo.
pause
exit /b 0

:section
>>"%REPORT%" echo.
>>"%REPORT%" echo -------------------- %~1 --------------------
exit /b 0
