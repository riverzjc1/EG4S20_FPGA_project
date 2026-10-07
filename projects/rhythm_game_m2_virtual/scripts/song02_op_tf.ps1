param([Parameter(Mandatory=$true)][string]$RunRoot,[ValidateSet('Backup','Write')][string]$Stage='Backup')
$ErrorActionPreference='Stop'
$taskRoot=[IO.Path]::GetFullPath($RunRoot)
if(!(Test-Path -LiteralPath $taskRoot)){throw 'Existing task directory required'}
function Check-Card {
 $d=Get-Disk -Number 2;$p=@(Get-Partition -DriveLetter G)
 if($d.BusType -ne 'USB' -or $d.SerialNumber.Trim() -ne '121220160204' -or $d.Size -ne 15931539456 -or $d.IsBoot -or $d.IsSystem -or $p.Count -ne 1 -or $p[0].DiskNumber -ne 2){throw 'Known TF identity mismatch'}
}
Start-Transcript -Path (Join-Path $taskRoot "tf-$Stage.log") -Force
try {
 Check-Card
 Add-Type -TypeDefinition @'
using System;using System.IO;using System.ComponentModel;using System.Runtime.InteropServices;using Microsoft.Win32.SafeHandles;
public static class Song02OpCard {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]static extern SafeFileHandle CreateFile(string n,uint a,uint s,IntPtr p,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll",SetLastError=true)]static extern bool DeviceIoControl(SafeFileHandle h,uint c,IntPtr i,uint n,byte[] o,uint z,out uint r,IntPtr p);
 static void Control(SafeFileHandle h,uint code){uint n;if(!DeviceIoControl(h,code,IntPtr.Zero,0,null,0,out n,IntPtr.Zero))throw new Win32Exception(Marshal.GetLastWin32Error());}
 static void Identity(SafeFileHandle h){byte[] b=new byte[12];uint n;if(h.IsInvalid || !DeviceIoControl(h,0x002D1080,IntPtr.Zero,0,b,12,out n,IntPtr.Zero) || n<12 || BitConverter.ToUInt32(b,4)!=2)throw new IOException("Raw handle disk identity mismatch");}
 static byte[] Read(FileStream s,long start,int size){byte[] b=new byte[size];s.Position=start;int p=0;while(p<size){int n=s.Read(b,p,size-p);if(n==0)throw new EndOfStreamException();p+=n;}return b;}
 static void SaveNew(string p,byte[] b){using(var s=new FileStream(p,FileMode.CreateNew,FileAccess.Write)){s.Write(b,0,b.Length);s.Flush(true);}}
 static void Equal(byte[] a,byte[] b){if(a.Length!=b.Length)throw new IOException("Length mismatch");for(int i=0;i<a.Length;i++)if(a[i]!=b[i])throw new IOException("Readback/preserved bytes mismatch at "+i);}
 static byte[] Headers(FileStream s){byte[] b=new byte[18*16384];for(int song=0;song<18;song++){long start=(262144L+song*65536L)*512L;Buffer.BlockCopy(Read(s,start,8192),0,b,song*16384,8192);Buffer.BlockCopy(Read(s,start+16777216L,8192),0,b,song*16384+8192,8192);}return b;}
 public static void Backup(string root){using(var h=CreateFile(@"\\.\PhysicalDrive2",0x80000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){Identity(h);using(var s=new FileStream(h,FileAccess.Read,4096,false)){SaveNew(Path.Combine(root,"tf-before-first128MiB.bin"),Read(s,0,134217728));SaveNew(Path.Combine(root,"tf-before-catalog.bin"),Headers(s));}}}
 public static void Write(string root,string payload){
  byte[] data=File.ReadAllBytes(payload);if(data.Length!=44261376)throw new IOException("Only the bounded 48-plate OP payload is allowed");
  byte[] expected=File.ReadAllBytes(Path.Combine(root,"tf-before-first128MiB.bin"));if(expected.Length!=134217728)throw new IOException("Backup length");
  byte[] headers=File.ReadAllBytes(Path.Combine(root,"tf-before-catalog.bin"));
  using(var v=CreateFile(@"\\.\G:",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){Identity(v);Control(v,0x00090018);
   try{Control(v,0x00090020);using(var h=CreateFile(@"\\.\PhysicalDrive2",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){Identity(h);
    using(var s=new FileStream(h,FileAccess.ReadWrite,4096,false)){
     Equal(Read(s,0,134217728),expected);Equal(Headers(s),headers);
     s.Position=75497472L;s.Write(data,0,data.Length);s.Flush(true);
     Buffer.BlockCopy(data,0,expected,75497472,data.Length);byte[] actual=Read(s,0,134217728);Equal(actual,expected);Equal(Headers(s),headers);
     SaveNew(Path.Combine(root,"tf-after-first128MiB.bin"),actual);
    }}}
   finally{Control(v,0x0009001C);}
  }
 }
}
'@
 if($Stage -eq 'Backup'){
  [Song02OpCard]::Backup($taskRoot)
  @{Status='BACKUP_ONLY_NO_CARD_WRITES';Disk=2;Serial='121220160204';PrefixSha256=(Get-FileHash ($taskRoot+'/tf-before-first128MiB.bin')).Hash;CatalogSha256=(Get-FileHash ($taskRoot+'/tf-before-catalog.bin')).Hash} | ConvertTo-Json | Set-Content ($taskRoot+'/tf-backup.json') -Encoding UTF8
 } else {
  $manifest=Get-Content ($taskRoot+'/media/native-rgb888/manifest.json') -Raw | ConvertFrom-Json
  if($manifest.offset -ne 75497472 -or $manifest.bytes -ne 44261376 -or $manifest.end_exclusive -ne 119758848){throw 'Unexpected payload bounds'}
  if((Get-FileHash -LiteralPath $manifest.payload).Hash -ne $manifest.sha256){throw 'Payload hash mismatch'}
  if(Test-Path ($taskRoot+'/tf-after-first128MiB.bin')){throw 'Already written; refusing repeat'}
  [Song02OpCard]::Write($taskRoot,$manifest.payload)
  @{Status='PASS_WRITE_FULL_PREFIX_READBACK_AND_CATALOG_PRESERVED';Disk=2;Serial='121220160204';PayloadSha256=$manifest.sha256;AfterSha256=(Get-FileHash ($taskRoot+'/tf-after-first128MiB.bin')).Hash;Offset=$manifest.offset;Bytes=$manifest.bytes;Completed=(Get-Date -Format o)} | ConvertTo-Json | Set-Content ($taskRoot+'/tf-write.json') -Encoding UTF8
 }
} catch {
 @{Status='FAILED';Stage=$Stage;Error=$_.Exception.Message} | ConvertTo-Json | Set-Content ($taskRoot+"/tf-$Stage-error.json") -Encoding UTF8
 throw
} finally {Stop-Transcript}
