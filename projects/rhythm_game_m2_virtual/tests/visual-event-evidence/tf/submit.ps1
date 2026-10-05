$ErrorActionPreference='Stop'
$taskRoot='E:/FPGA_Sim/visual_event_card_20261005_01'
$tool="$taskRoot/pc_tool/chart_cli.py"
$python='E:/FPGA_Sim/m6_venv/Scripts/python.exe'
$review='E:/FPGA_Sim/visual_event_review_20261005_01'
Start-Transcript -Path "$taskRoot/privileged.log"
try {
 $accept=Get-Content "$review/software-acceptance.json" -Raw | ConvertFrom-Json
 if($accept.result -ne 'FUNCTIONAL_AND_ROUTED_PASS_WITH_DOCUMENTED_TESTBENCH_REPAIR'){throw 'Software candidate not accepted'}
 if(!(Test-Path "$review/download/TEST_ONLY_M6_VISUAL_EVENT.bit")){throw 'Candidate bit missing'}
 & $python $tool tf-status --drive G: 2>&1 | Out-File "$taskRoot/custom-before.json" -Encoding utf8
 if($LASTEXITCODE -ne 0){throw "tf-status exit $LASTEXITCODE"}
 & $python $tool song-status --drive G: 2>&1 | Out-File "$taskRoot/library-before.json" -Encoding utf8
 if($LASTEXITCODE -ne 0){throw "song-status exit $LASTEXITCODE"}
 $before=Get-Content "$taskRoot/library-before.json" -Raw | ConvertFrom-Json
 $five=@($before.tracks | Where-Object song -eq 5)
 if($five.Count -ne 1 -or $null -ne $five[0].selected){throw 'Song05 is not the expected empty demo slot; no write'}
 & $python $tool song-import --pack "$review/song05-visual-demo.zip" --songs 5 --drive G: --backup "$taskRoot/backup" 2>&1 | Out-File "$taskRoot/submission.json" -Encoding utf8
 if($LASTEXITCODE -ne 0){throw "song-import exit $LASTEXITCODE"}
 & $python $tool song-status --drive G: 2>&1 | Out-File "$taskRoot/library-after.json" -Encoding utf8
 if($LASTEXITCODE -ne 0){throw "song-status exit $LASTEXITCODE"}
 & $python $tool tf-status --drive G: 2>&1 | Out-File "$taskRoot/custom-after.json" -Encoding utf8
 if($LASTEXITCODE -ne 0){throw "tf-status exit $LASTEXITCODE"}
 if((Get-Content "$taskRoot/custom-before.json" -Raw) -ne (Get-Content "$taskRoot/custom-after.json" -Raw)){throw 'Legacy CUSTOM metadata changed'}
 $after=Get-Content "$taskRoot/library-after.json" -Raw | ConvertFrom-Json
 foreach($track in $before.tracks){
   if($track.song -eq 5){continue}
   $other=@($after.tracks | Where-Object song -eq $track.song)
   if($other.Count -ne 1 -or ($track | ConvertTo-Json -Depth 12 -Compress) -ne ($other[0] | ConvertTo-Json -Depth 12 -Compress)){throw "Existing song $($track.song) changed"}
 }
 $written=@($after.tracks | Where-Object song -eq 5)
 if($written.Count -ne 1 -or $written[0].track.notes -ne 60 -or $written[0].track.events -ne 13 -or $written[0].track.images -ne 3){throw 'Written Song05 metadata mismatch'}
 'PASS' | Set-Content "$taskRoot/result.txt"
} catch {
 $_ | Out-String | Set-Content "$taskRoot/result.txt"
 exit 1
} finally {Stop-Transcript}
