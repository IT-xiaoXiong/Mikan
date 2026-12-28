// Build-time only. Use Windows' shader compiler, no IDE required.
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;

public static class MikanShaders {
    [ComImport, Guid("8BA5FB08-5195-40e2-AC58-0D989C3A0102"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Blob {
        [PreserveSig] IntPtr GetBufferPointer();
        [PreserveSig] UIntPtr GetBufferSize();
    }
    [DllImport("d3dcompiler_47.dll", CharSet = CharSet.Ansi, ExactSpelling = true)]
    static extern int D3DCompile(byte[] data, UIntPtr size, string filename, IntPtr defines, IntPtr includes,
        string entry, string profile, uint flags, uint extra, out Blob code, out Blob errors);
    static byte[] Read(Blob b) {
        var bytes = new byte[b.GetBufferSize().ToUInt32()];
        Marshal.Copy(b.GetBufferPointer(), bytes, 0, bytes.Length);
        return bytes;
    }
    public static void Build(string directory) {
        byte[] bytes = File.ReadAllBytes(Path.Combine(directory, "Mikan.hlsl"));
        foreach (var entry in new [] {"triangleVS","buildFields","blurFieldH","blurFieldV","compositeCat"}) {
            Blob code, errors;
            int hr = D3DCompile(bytes, (UIntPtr)bytes.Length, "Mikan.hlsl", IntPtr.Zero, IntPtr.Zero,
                entry, entry == "triangleVS" ? "vs_5_0" : "ps_5_0", 1u << 15, 0, out code, out errors);
            if (errors != null) Console.WriteLine(Encoding.UTF8.GetString(Read(errors)).TrimEnd('\0'));
            if (hr < 0) throw new InvalidOperationException(entry + " did not compile");
            var result = Read(code);
            File.WriteAllBytes(Path.Combine(directory, entry + ".cso"), result);
            Console.WriteLine(entry + " " + result.Length);
        }
    }
}
