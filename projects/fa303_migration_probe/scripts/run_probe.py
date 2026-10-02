"""Read vendor zip; normalize project XML; simulate before TD implementation.

No edits to vendor zip, installed TD, or the HX4S20C production project.
"""
import argparse
import csv
import hashlib
import json
import pathlib
import re
import subprocess
import xml.etree.ElementTree as ET
import zipfile

parser = argparse.ArgumentParser()
parser.add_argument('--run-root', required=True)
parser.add_argument('--pack', default='E:/BaiduNetdiskDownload/Anlogic FA303 Data Pack')
parser.add_argument('--td-root', default='E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116')
parser.add_argument('--modelsim', default='E:/modeltech64_10.4/win64/vsim.exe')
parser.add_argument('--powershell', default='C:/Users/sanduo/.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')
args = parser.parse_args()
run = pathlib.Path(args.run_root).resolve()
if not str(run).isascii() or ' ' in str(run):
    raise ValueError('Use a NEW ASCII run path without spaces')
run.mkdir(parents=True, exist_ok=False)
project = pathlib.Path(__file__).resolve().parents[1]
projects = project.parent
td = pathlib.Path(args.td_root)
archive = pathlib.Path(args.pack)/'参考例程/Anlogic EG4X20 Example.zip'
inputs = [archive, pathlib.Path(__file__).resolve(), td/'arch/eagle_20.db']

def command(argv, cwd, log):
    print('RUN',cwd.name,argv[0],flush=True)
    with (cwd/log).open('w',encoding='utf8') as out:
        result = subprocess.run([str(x) for x in argv],cwd=cwd,stdin=subprocess.DEVNULL,stdout=out,stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError(f'Exit {result.returncode}: {cwd/log}')

def make_project(work, top, sources):
    p = ET.Element('Project',Version='3',Minor='2')
    ET.SubElement(p,'Project_Created_Time')
    ET.SubElement(p,'TD_Version').text='6.2.168116'
    ET.SubElement(p,'Name').text='probe'
    hw=ET.SubElement(p,'HardWare')
    ET.SubElement(hw,'Family').text='EG4'
    ET.SubElement(hw,'Device').text='EG4X20BG256'
    ET.SubElement(hw,'Speed')
    vs=ET.SubElement(ET.SubElement(p,'Source_Files'),'Verilog')
    for i,name in enumerate(sources,1):
        info=ET.SubElement(ET.SubElement(vs,'File',Path=name),'FileInfo')
        for key,value in [('UsedInSyn','true'),('UsedInP&R','true'),('BelongTo','design_1'),('CompileOrder',str(i))]:
            ET.SubElement(info,'Attr',Name=key,Val=value)
    sets=ET.SubElement(p,'FileSets');ET.SubElement(sets,'FileSet',Name='design_1',Type='DesignFiles')
    top_xml=ET.SubElement(p,'TOP_MODULE')
    for key,value in [('LABEL',top),('MODULE',top),('CREATEINDEX','user')]:ET.SubElement(top_xml,key).text=value
    for key in ['Property','Device_Settings','Configurations']:ET.SubElement(p,key)
    ET.indent(p)
    ET.ElementTree(p).write(work/'probe.prj',encoding='utf8',xml_declaration=True)

def implementation(work, top, board=False):
    commands=['import_device eagle_20.db -package EG4X20BG256','open_project probe.prj',f'elaborate -top {top}']
    if board:commands += ['read_adc probe.adc']
    commands += ['read_sdc probe.sdc','optimize_rtl','report_area -file rtl.area',
                 'optimize_gate -packarea gate.area','legalize_phy_inst','update_timing',
                 'report_timing_summary -file gate.timing','place','route','update_timing -mode final',
                 'report_area -io_info -file routed.area','report_timing_summary -file routed.timing',
                 'report_timing_status -file routed.ts','export_db routed.db',
                 'puts "FA303_PROBE_IMPLEMENTATION_FINISHED"']
    (work/'run.tcl').write_text('if {[catch {\n'+'\n'.join(commands)+'\n} reason]} {puts stderr $reason; exit 1}\nexit 0\n',encoding='ascii')
    command([td/'bin/td_commands_prompt.exe','run.tcl'],work,'td-console.log')
    log=(work/'td-console.log').read_text(errors='replace')
    if 'FA303_PROBE_IMPLEMENTATION_FINISHED' not in log or not (work/'routed.timing').is_file():
        raise RuntimeError(f'Missing routed outcome: {work}')
    timing=(work/'routed.timing').read_text(errors='replace')
    area=(work/'routed.area').read_text(errors='replace')
    result={'setup_wns':re.search(r'SWNS:\s*([+-]?[\d.]+)ns',timing).group(1),
            'hold_wns':re.search(r'HWNS:\s*([+-]?[\d.]+)ns',timing).group(1),
            'resources':{k:int(v) for k,v in re.findall(r'^#(lut|reg|bram|mult|dsp)\s+(\d+)',area,re.M)}}
    print(top,result,flush=True)
    return result

led=run/'led';led.mkdir()
with zipfile.ZipFile(archive) as z:
    for name in ['LED_Run.v','LED_run.adc','LED_Run.al']:
        (led/name).write_bytes(z.read('01-LED_Run/'+name))
    # Legacy TD files contain a literal ampersand in UsedInP&R.
    original=ET.fromstring((led/'LED_Run.al').read_text(encoding='utf8').replace('&','&amp;'))
    if original.findtext('HardWare/Device')!='EG4X20BG256':raise ValueError('Unexpected vendor target')
make_project(led,'LED_Run',['LED_Run.v'])
# Preserve location assignments; add explicit bank-compatible I/O standard.
adc=(led/'LED_run.adc').read_text()
adc=re.sub(r'(?i)(LOCATION\s*=\s*\w+;)',r'\1 IOSTANDARD = LVCMOS33; PULLTYPE = NONE;',adc)
(led/'probe.adc').write_text(adc,encoding='ascii')
(led/'probe.sdc').write_text('create_clock -name clk50 -period 20 [get_ports {CLK_50M}]\n',encoding='ascii')
tb=project/'src/sim/tb_fa303_led.sv';inputs.append(tb)
(led/tb.name).write_bytes(tb.read_bytes())
(led/'check.do').write_text('onerror {quit -code 1 -force}\nonbreak {quit -code 1 -force}\nvlib work\nvlog LED_Run.v\nvlog -sv tb_fa303_led.sv\nvsim work.tb_fa303_led\nrun -all\nquit -code 0 -force\n')
command([args.modelsim,'-c','-l','simulation.log','-do','check.do'],led,'sim-console.log')
if 'PASS: FA303 original LED RTL' not in (led/'simulation.log').read_text():raise RuntimeError('LED test not complete')
result={'scope':'FA303 compatibility probes; not full media migration','led':implementation(led,'LED_Run',board=True)}
# Only the LED bitstream is generated, after positive internal setup/hold checks.
if float(result['led']['setup_wns'].removesuffix('ns'))>=0 and float(result['led']['hold_wns'].removesuffix('ns'))>=0:
    (led/'bitgen.tcl').write_text('if {[catch {\nimport_device eagle_20.db -package EG4X20BG256\nopen_project probe.prj\nimport_db routed.db\nbitgen -bit fa303_led_probe.bit\n} reason]} {puts stderr $reason; exit 1}\nexit 0\n')
    command([td/'bin/td_commands_prompt.exe','bitgen.tcl'],led,'bitgen-console.log')
    if not (led/'fa303_led_probe.bit').is_file():raise RuntimeError('LED bitstream missing')
    result['led']['bitstream_sha256']=hashlib.sha256((led/'fa303_led_probe.bit').read_bytes()).hexdigest()
(run/'result.json').write_text(json.dumps(result,indent=2),encoding='utf8')

# Use existing lifecycle regression (the wrapper adds only port wiring).
inputs.append(projects/'rhythm_game_m2_virtual/scripts/run_s4_validation.ps1')
command([args.powershell,'-NoProfile','-ExecutionPolicy','Bypass','-File',projects/'rhythm_game_m2_virtual/scripts/run_s4_validation.ps1',
         '-RunRoot',run/'lifecycle','-Cases','lifecycle'],run,'lifecycle-console.log')
game=run/'game_logic';game.mkdir()
paths=[projects/'rhythm_game_mvp/src/hdl'/f'{n}.v' for n in ['rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer']]
paths += [projects/'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v']
paths += [projects/'rhythm_game_m2_virtual/src/hdl'/f'{n}.v' for n in ['m2v_pcm_sequence','m2v_ui_snapshot','m2v_ui_compositor','m2v_game_scene']]
paths += [project/'src/hdl/fa303_game_logic_probe.v']
for path in paths:inputs.append(path);(game/path.name).write_bytes(path.read_bytes())
make_project(game,'fa303_game_logic_probe',[p.name for p in paths])
(game/'probe.sdc').write_text('create_clock -name game_clk -period 20 [get_ports {game_clk}]\ncreate_clock -name pix_clk -period 40 [get_ports {pix_clk}]\n# No I/O contract or broad false-path exceptions: diagnostic only.\n')
result['game_logic']=implementation(game,'fa303_game_logic_probe')
result['game_logic']['bitstream']='NOT_GENERATED: no validated board interface'
result['full_media']='NOT_MIGRATED: external x16 SDRAM and HDMI hardware pending'
(run/'result.json').write_text(json.dumps(result,indent=2),encoding='utf8')
with (run/'sources-sha256.csv').open('w',newline='',encoding='utf8') as f:
    writer=csv.writer(f);writer.writerow(['Path','Hash'])
    for path in inputs:writer.writerow([str(path),hashlib.sha256(path.read_bytes()).hexdigest()])
print('FA303 requested conversion probes complete:',run,flush=True)
