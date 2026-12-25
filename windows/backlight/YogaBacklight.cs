// Yoga Book YB1-X90 on Windows: sends the Windows brightness level to the LP8557 backlight controller.
// Needs the MSFT8000 (RhProxy) device for I2C4 from the patched DSDT. Runs as SYSTEM from a startup task.
using System;
using System.IO;
using System.Management;
using System.Threading;
using Windows.Devices.I2c;
using Windows.Foundation;

static class YogaBacklight
{
    const string Bus = @"\\?\ACPI#MSFT8000#1#{a11ee3c6-8421-4202-a3e7-b91ff90188e4}\I2C4";
    const byte Cmd = 0x00, Level = 0x04, Config = 0x10;
    static readonly string LogFile = Path.ChangeExtension(typeof(YogaBacklight).Assembly.Location, ".log");
    static int logged;

    static void Log(string s)
    {
        if (logged++ > 200) return;
        try { File.AppendAllText(LogFile, DateTime.Now.ToString("HH:mm:ss ") + s + "\r\n"); } catch { }
    }

    static I2cDevice Open()
    {
        var c = new I2cConnectionSettings(0x2C);
        c.BusSpeed = I2cBusSpeed.FastMode;
        IAsyncOperation<I2cDevice> op = I2cDevice.FromIdAsync(Bus, c);
        for (int i = 0; i < 100 && op.Status == AsyncStatus.Started; i++) Thread.Sleep(50);
        if (op.Status != AsyncStatus.Completed) throw new Exception("open: " + op.Status + " " + op.ErrorCode);
        I2cDevice d = op.GetResults();
        if (d == null) throw new Exception("I2C4 not available");
        return d;
    }

    static byte Get(I2cDevice d, byte reg)
    {
        var b = new byte[1];
        d.WriteRead(new byte[] { reg }, b);
        return b[0];
    }

    static int Percent()
    {
        using (var s = new ManagementObjectSearcher(@"root\wmi", "SELECT CurrentBrightness FROM WmiMonitorBrightness WHERE Active=TRUE"))
            foreach (ManagementObject o in s.Get()) using (o) return Convert.ToInt32(o["CurrentBrightness"]);
        return -1;
    }

    static void Apply(I2cDevice d, int percent)
    {
        if (percent < 0) return;
        if (percent > 100) percent = 100;
        byte v = (byte)(12 + Math.Round(243 * Math.Pow(percent / 100.0, 1.5)));
        if (Get(d, Config) != 0x86 || (Get(d, Cmd) & 1) == 0)
        {
            // register level multiplied by the panel's PWM, so the backlight goes off together with the panel
            d.Write(new byte[] { Cmd, 0 });
            d.Write(new byte[] { Level, v });
            d.Write(new byte[] { Config, 0x86 });
            d.Write(new byte[] { Cmd, 1 });
            Log("init, level " + v);
        }
        else if (Get(d, Level) != v)
        {
            d.Write(new byte[] { Level, v });
            Log(percent + "% -> " + v);
        }
    }

    static void Main()
    {
        while (true)
        {
            try
            {
                using (I2cDevice d = Open())
                using (var w = new ManagementEventWatcher(@"root\wmi", "SELECT * FROM WmiMonitorBrightnessEvent"))
                {
                    w.Options.Timeout = TimeSpan.FromSeconds(10);
                    w.Start();
                    Apply(d, Percent());
                    while (true)
                    {
                        int p;
                        try { using (ManagementBaseObject e = w.WaitForNextEvent()) p = Convert.ToInt32(e["Brightness"]); }
                        catch (ManagementException x)
                        {
                            if (x.ErrorCode != ManagementStatus.Timedout) throw;
                            p = Percent();   // also restores the setup after sleep
                        }
                        Apply(d, p);
                    }
                }
            }
            catch (Exception x) { Log("error: " + x.Message); Thread.Sleep(5000); }
        }
    }
}
