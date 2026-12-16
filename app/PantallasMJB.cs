using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class PantallasMJB {
    [StructLayout(LayoutKind.Sequential)] public struct LUID { public uint Low; public int High; }
    [StructLayout(LayoutKind.Sequential)] public struct RATIONAL { public uint Num; public uint Den; }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_SOURCE { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_TARGET { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology; public uint rotation; public uint scaling; public RATIONAL refreshRate; public uint scanLineOrdering; public int targetAvailable; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] public struct PATH_INFO { public PATH_SOURCE sourceInfo; public PATH_TARGET targetInfo; public uint flags; }
    [StructLayout(LayoutKind.Sequential)] public struct SIZE2D { public uint cx; public uint cy; }
    [StructLayout(LayoutKind.Sequential)] public struct VIDEO_SIGNAL { public ulong pixelRate; public RATIONAL hSyncFreq; public RATIONAL vSyncFreq; public SIZE2D activeSize; public SIZE2D totalSize; public uint videoStandard; public uint scanLineOrdering; }
    [StructLayout(LayoutKind.Sequential)] public struct POINTL { public int x; public int y; }
    [StructLayout(LayoutKind.Explicit)] public struct MODE_INFO {
        [FieldOffset(0)] public uint infoType; [FieldOffset(4)] public uint id; [FieldOffset(8)] public LUID adapterId;
        [FieldOffset(16)] public VIDEO_SIGNAL targetMode;
        [FieldOffset(16)] public uint srcWidth; [FieldOffset(20)] public uint srcHeight; [FieldOffset(24)] public uint srcFormat; [FieldOffset(28)] public POINTL srcPosition;
        [FieldOffset(16)] private ulong pad0; [FieldOffset(24)] private ulong pad1; [FieldOffset(32)] private ulong pad2; [FieldOffset(40)] private ulong pad3; [FieldOffset(48)] private ulong pad4; [FieldOffset(56)] private ulong pad5;
    }
    [StructLayout(LayoutKind.Sequential)] public struct HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct TARGET_NAME {
        public HEADER header; public uint flags; public uint outputTechnology; public ushort edidManufactureId; public ushort edidProductCodeId; public uint connectorInstance;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string monitorFriendlyDeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string monitorDevicePath; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct SOURCE_NAME {
        public HEADER header; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string viewGdiDeviceName; }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint np, out uint nm);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint np, [Out] PATH_INFO[] p, ref uint nm, [Out] MODE_INFO[] m, IntPtr topo);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint np, [Out] PATH_INFO[] p, ref uint nm, [Out] MODE_INFO[] m, out uint topo);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref TARGET_NAME t);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref SOURCE_NAME s);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct ADAPTER_NAME {
        public HEADER header; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string adapterDevicePath; }
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref ADAPTER_NAME a);
    [DllImport("user32.dll")] static extern int SetDisplayConfig(uint np, IntPtr p, uint nm, IntPtr m, uint flags);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public ushort dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public uint dmFields;
        public int dmPositionX, dmPositionY; public uint dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public ushort dmLogPixels; public uint dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public uint dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string dev, int mode, ref DEVMODE dm);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string dev, ref DEVMODE dm, IntPtr hwnd, uint flags, IntPtr p);

    // Modos de 32 bits: "ancho x alto @ hz"
    public static string[] Modos(string dev) {
        var res = new List<string>(); var dm = new DEVMODE(); dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
        for (int i = 0; EnumDisplaySettingsW(dev, i, ref dm); i++) {
            if (dm.dmBitsPerPel != 32) continue;
            string s = dm.dmPelsWidth + "x" + dm.dmPelsHeight + "@" + dm.dmDisplayFrequency;
            if (!res.Contains(s)) res.Add(s);
        }
        return res.ToArray();
    }
    public static string Actual(string dev) {
        var dm = new DEVMODE(); dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettingsW(dev, -1, ref dm)) return "";
        return dm.dmPelsWidth + "x" + dm.dmPelsHeight + "@" + dm.dmDisplayFrequency;
    }
    // CDS_UPDATEREGISTRY (1): queda guardado para esta combinación de pantallas
    public static int PonerModo(string dev, uint w, uint h, uint hz) {
        var dm = new DEVMODE(); dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettingsW(dev, -1, ref dm)) return -99;
        dm.dmPelsWidth = w; dm.dmPelsHeight = h; dm.dmDisplayFrequency = hz;
        dm.dmFields = 0x80000 | 0x100000 | 0x400000;   // ancho, alto, frecuencia
        return ChangeDisplaySettingsExW(dev, ref dm, IntPtr.Zero, 1, IntPtr.Zero);
    }

    const uint QDC_ALL_PATHS = 1, QDC_ONLY_ACTIVE_PATHS = 2, QDC_DATABASE_CURRENT = 4;

    // 1 = solo interna, 2 = duplicar, 4 = extender, 8 = solo externa
    public static uint Topologia() {
        uint np, nm; GetDisplayConfigBufferSizes(QDC_DATABASE_CURRENT, out np, out nm);
        var p = new PATH_INFO[np]; var m = new MODE_INFO[nm]; uint t;
        int r = QueryDisplayConfig(QDC_DATABASE_CURRENT, ref np, p, ref nm, m, out t);
        return r == 0 ? t : 0;
    }

    // SDC_APPLY (0x80) | topologia (1,2,4,8)
    public static int PonerTopologia(uint topo) { return SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, 0x80 | topo); }

    public static string[] Activas() {
        uint np, nm; GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, out np, out nm);
        var p = new PATH_INFO[np]; var m = new MODE_INFO[nm];
        if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, ref np, p, ref nm, m, IntPtr.Zero) != 0) return new string[0];
        var res = new List<string>();
        for (int i = 0; i < np; i++) {
            var tn = new TARGET_NAME(); tn.header.type = 2; tn.header.size = (uint)Marshal.SizeOf(typeof(TARGET_NAME));
            tn.header.adapterId = p[i].targetInfo.adapterId; tn.header.id = p[i].targetInfo.id; DisplayConfigGetDeviceInfo(ref tn);
            var sn = new SOURCE_NAME(); sn.header.type = 1; sn.header.size = (uint)Marshal.SizeOf(typeof(SOURCE_NAME));
            sn.header.adapterId = p[i].sourceInfo.adapterId; sn.header.id = p[i].sourceInfo.id; DisplayConfigGetDeviceInfo(ref sn);
            uint w = 0, h = 0; int x = 0, y = 0;
            uint si = p[i].sourceInfo.modeInfoIdx;
            if (si < nm && m[si].infoType == 1) { w = m[si].srcWidth; h = m[si].srcHeight; x = m[si].srcPosition.x; y = m[si].srcPosition.y; }
            double hz = p[i].targetInfo.refreshRate.Den == 0 ? 0 : (double)p[i].targetInfo.refreshRate.Num / p[i].targetInfo.refreshRate.Den;
            string edid = "";
            ushort mid = tn.edidManufactureId; mid = (ushort)((mid >> 8) | (mid << 8));
            if (mid != 0) edid = "" + (char)('A' - 1 + ((mid >> 10) & 31)) + (char)('A' - 1 + ((mid >> 5) & 31)) + (char)('A' - 1 + (mid & 31));
            // Gráfica que controla la salida (ruta PCI: VEN_10DE = NVIDIA, VEN_1002 = AMD, VEN_8086 = Intel)
            var an = new ADAPTER_NAME(); an.header.type = 4; an.header.size = (uint)Marshal.SizeOf(typeof(ADAPTER_NAME));
            an.header.adapterId = p[i].targetInfo.adapterId; DisplayConfigGetDeviceInfo(ref an);
            res.Add(string.Format("{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}|{10}", sn.viewGdiDeviceName, tn.monitorFriendlyDeviceName, edid,
                p[i].targetInfo.outputTechnology, w, h, Math.Round(hz, 2), x, y, tn.monitorDevicePath, an.adapterDevicePath));
        }
        return res.ToArray();
    }
}
