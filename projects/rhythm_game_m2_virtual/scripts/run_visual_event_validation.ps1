param([string]$RunRoot=('E:/FPGA_Sim/visual_events_'+(Get-Date -Format yyyyMMdd_HHmmss)),
      [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
      [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
      [string]$TdRoot='E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116',
      [string]$OfficialHdl='E:/FPGA_Sim/hx4s20_official_2026/lab_ex5_i2s/src/user_source/hdl_source')
$ErrorActionPreference='Stop'
if((Test-Path $RunRoot) -or $RunRoot -match '[^\x00-\x7F ]' -or $RunRoot.Contains(' ')){throw 'Fresh ASCII run directory required'}
$project=Split-Path $PSScriptRoot -Parent
& $Python (Join-Path $project 'tools/m6_chart/test_visual_events.py') --vectors $RunRoot
if($LASTEXITCODE -ne 0){throw 'Visual vectors failed'}
& $Python -m unittest discover -s (Join-Path $project 'tools/m6_chart') -p 'test_*.py' -v *> "$RunRoot/pc-tests.log"
if($LASTEXITCODE -ne 0){throw 'PC regression failed'}
$files=@()
foreach($n in @('m2v_chart_tf','m2v_custom_chart','m2v_visual_events')){$files+=Join-Path $project "src/hdl/$n.v"}
foreach($n in @('events','tf')){$files+=Join-Path $project "src/sim/tb_m2v_visual_$n.sv"}
$lib=Join-Path $TdRoot 'sim_release/eg4'
foreach($n in @('eg_phy_glbl','eg_logic_io','eg_logic_bram','eg_phy_bram','eg_logic_ramfifo')){$files+=Join-Path $lib "$n.v"}
$files+=Join-Path $OfficialHdl 'IP/afifo_32_16_256.v'
foreach($f in $files){Copy-Item -LiteralPath $f $RunRoot}
$files | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Push-Location $RunRoot
try{
    foreach($case in @('events','tf')){
        $top="tb_m2v_visual_$case"
        @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',
          'vlog -permissive eg_phy_glbl.v eg_logic_io.v eg_logic_bram.v eg_phy_bram.v eg_logic_ramfifo.v afifo_32_16_256.v m2v_chart_tf.v m2v_custom_chart.v m2v_visual_events.v',
          "vlog -sv $top.sv","vsim -t ps work.$top work.glbl",'run -all','quit -code 0 -force') | Set-Content "$case.do" -Encoding ASCII
        & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
        $code=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
        Select-String "$case.log" -Pattern 'PASS:|\*\* (Error|Fatal|Warning)' | ForEach-Object {$_.Line}
        $warnings=@($log -split "`n" | Where-Object {$_ -match '\*\* Warning:' -and $_ -notmatch 'afifo_32_16_256.v\(231\)'})
        if($code -ne 0 -or $log -notmatch 'PASS: VISUAL' -or $log -match '\*\* (Error|Fatal)' -or $warnings.Count){throw "Visual $case failed"}
    }
    @{Result='PASS';Scope='PC + byte-memory events + actual TF FIFO/parser; system and physical verification separate'} | ConvertTo-Json | Set-Content summary.json -Encoding UTF8
}finally{Pop-Location}
