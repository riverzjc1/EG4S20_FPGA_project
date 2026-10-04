$ErrorActionPreference='Stop'
$taskRoot='E:/FPGA_Sim/m6tf_card_20261005_04'
$py='E:/FPGA_Sim/m6_venv/Scripts/python.exe'
$cli='E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/rhythm_game_m2_virtual/tools/m6_chart/chart_cli.py'
$kit='E:/FPGA_Sim/m6tf_delivery_20261005_01/pc_tool/examples'
Start-Transcript -Path "$taskRoot/admin-transcript.log"
try {
 function Invoke-Chart([string]$label,[string[]]$chartArgs){
  & $py $cli @chartArgs 2>&1 | Tee-Object -FilePath "$taskRoot/$label.json" | Out-Host
  if($LASTEXITCODE -ne 0){throw "CLI failed at $label, exit=$LASTEXITCODE"}
  return (Get-Content "$taskRoot/$label.json" -Raw | ConvertFrom-Json)
 }
 $initial=Invoke-Chart '01-initial-status' @('tf-status','--drive','G:')
 foreach($step in @(
   @{Name='02-import-A';File='CUSTOM-A.m6';Notes=4},
   @{Name='03-import-B';File='CUSTOM-B.m6';Notes=16},
   @{Name='04-import-STRESS';File='CUSTOM-STRESS.m6';Notes=1024},
   @{Name='05-delete';File='';Notes=0},
   @{Name='06-final-A';File='CUSTOM-A.m6';Notes=4})){
  $argsForChart=if($step.File){@('tf-import',"$kit/$($step.File)",'--drive','G:','--backup',"$taskRoot/$($step.Name)-before.bin")}else{@('tf-delete','--drive','G:','--backup',"$taskRoot/$($step.Name)-before.bin")}
  $result=Invoke-Chart $step.Name $argsForChart
  if($result.custom.notes -ne $step.Notes){throw "Wrong note count at $($step.Name)"}
  if(-not $step.File -and -not $result.custom.deleted){throw 'Tombstone missing'}
 }
 $final=Invoke-Chart '07-final-status' @('tf-status','--drive','G:')
 if($final.custom.notes -ne 4 -or $final.custom.song -ne 0 -or $final.custom.deleted){throw 'Final CUSTOM-A mismatch'}
 @{Result='PASS';Scope='Physical TF PC tool import4/replace16/replace1024/delete/reimport4/readback; each write verifies fixed protected media prefix';Final='CUSTOM-A Song01 4 notes';PhysicalFPGA='NOT_MEASURED';Completed=(Get-Date -Format o)} | ConvertTo-Json | Set-Content "$taskRoot/summary.json" -Encoding UTF8
} catch {
 @{Result='FAILED';Error=$_.Exception.Message;Completed=(Get-Date -Format o)} | ConvertTo-Json | Set-Content "$taskRoot/summary.json" -Encoding UTF8
} finally {Stop-Transcript}
