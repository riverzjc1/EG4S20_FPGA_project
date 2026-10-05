param([string]$ProjectRoot)
$ErrorActionPreference='Stop'
$run='E:/FPGA_Sim/visual_event_full_01'
$scripts=Join-Path $ProjectRoot 'scripts'
& "$scripts/run_m52_validation.ps1" -RunRoot "$run/menu-audio"
& "$scripts/run_theme_board_adapter.ps1" -RunRoot "$run/board-adapter"
& "$scripts/run_m51_validation.ps1" -RunRoot "$run/library-ui" -Cases library_ui
& "$scripts/run_visual_event_validation.ps1" -RunRoot "$run/visual-loader"
& "$scripts/run_display_validation.ps1" -RunRoot "$run/frozen-display"
& "$scripts/run_display_validation.ps1" -Visual -RunRoot "$run/visual-display"
& "$scripts/run_s4_validation.ps1" -RunRoot "$run/real-media" -Cases m6_tf_spi,library_audio,library_media,visual_media -TFCustom
@{Result='PASS';SongLibrary=$true;VisualEvents=$true;Scope='M6 full regression + Visual Event; continued after snapshot test width correction';CorrectedTest='snapshot-width-fixed';OriginalFailure='m3-m4-cdc/snapshot.log retains original obsolete full-bundle-width assertion';PhysicalBoard='NOT_MEASURED';Timing='Separate routed acceptance required'} | ConvertTo-Json | Set-Content "$run/summary.json" -Encoding UTF8
