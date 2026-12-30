$dll = "$env:ProgramFiles\KALAS\TamilTypewriter\x64\KalasTamilTypewriter.dll"
$id  = '{E3BC993D-804F-4F9D-8D4A-8B350F5494DF}'
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct KProfile { public uint type; public ushort lang; public Guid clsid, profile, cat; public IntPtr sub; public uint caps; public IntPtr hkl; public uint flags; }
[ComImport, Guid("71C6E74C-0F28-11D8-A82A-00065B84435C"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface KMgr {
  [PreserveSig] int Activate(uint type, ushort lang, ref Guid clsid, ref Guid profile, IntPtr hkl, uint flags);
  [PreserveSig] int Deactivate(uint type, ushort lang, ref Guid clsid, ref Guid profile, IntPtr hkl, uint flags);
  [PreserveSig] int GetProfile(uint type, ushort lang, ref Guid clsid, ref Guid profile, IntPtr hkl, out KProfile p);
}
public static class K {
  [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr LoadLibrary(string f);
  public static string Load(string f) { return LoadLibrary(f) != IntPtr.Zero ? "OK" : "FAILED, error " + Marshal.GetLastWin32Error(); }
  public static string Try() {
    Guid c = new Guid("E3BC993D-804F-4F9D-8D4A-8B350F5494DF"), g = new Guid("06FA42D2-CAE5-4A9A-8DF1-AB0B7B9D26B8");
    var m = (KMgr)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("33C53A50-F456-4884-B049-85FD643ECFED")));
    KProfile p; int a = m.GetProfile(1, 0x449, ref c, ref g, IntPtr.Zero, out p);
    int b = m.Activate(1, 0x449, ref c, ref g, IntPtr.Zero, 0x20000004);
    return string.Format("GetProfile 0x{0:X8} flags 0x{1:X}, Activate 0x{2:X8}", a, p.flags, b);
  }
}
'@
"1 load DLL:   " + [K]::Load($dll)
"2 COM object: " + $(try { $null -ne [Activator]::CreateInstance([type]::GetTypeFromCLSID($id)) } catch { $_.Exception.GetBaseException().Message })
"3 registered: " + (Get-ItemProperty "HKLM:\SOFTWARE\Classes\CLSID\$id\InprocServer32" -ErrorAction SilentlyContinue).'(default)'
"4 profile:    " + [K]::Try()
"5 HKLM:"; Get-ChildItem "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$id" -Recurse -ErrorAction SilentlyContinue | % { "   " + $_.Name.Split('}',2)[1] + "  " + (($_.Property | % { "$_=" + $_.Length }) -join ' ') }
"6 HKCU:"; Get-ChildItem "HKCU:\Software\Microsoft\CTF\TIP\$id" -Recurse -ErrorAction SilentlyContinue | % { "   " + $_.Name.Split('}',2)[1] + "  Enable=" + $_.GetValue('Enable') }
"7 rights:"; (Get-Acl $dll).Access | % { "   $($_.IdentityReference) $($_.AccessControlType) $($_.FileSystemRights)" }
