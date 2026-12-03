using System.Diagnostics;
using System.Reflection;
using System.Text;

namespace BuildbookSetup;

internal static class Program
{
    [STAThread]
    private static int Main()
    {
        var tempRoot = Path.Combine(Path.GetTempPath(), "Buildbook-Setup-" + Guid.NewGuid().ToString("N"));
        try
        {
            Directory.CreateDirectory(tempRoot);
            Extract("BuildbookSetup.buildbook-setup.ps1", Path.Combine(tempRoot, "buildbook-setup.ps1"));
            Extract("BuildbookSetup.install-buildbook.ps1", Path.Combine(tempRoot, "install-buildbook.ps1"));
            Extract("BuildbookSetup.verify-buildbook-package.mjs", Path.Combine(tempRoot, "verify-buildbook-package.mjs"));
            Extract("BuildbookSetup.test-buildbook-ready.ps1", Path.Combine(tempRoot, "test-buildbook-ready.ps1"));
            var psi = new ProcessStartInfo
            {
                FileName = ResolvePowerShell(),
                Arguments = $"-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File \"{Path.Combine(tempRoot, "buildbook-setup.ps1")}\"",
                WorkingDirectory = tempRoot,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };
            using var child = Process.Start(psi) ?? throw new InvalidOperationException("Не удалось запустить мастер Buildbook.");
            var stdout = child.StandardOutput.ReadToEndAsync();
            var stderr = child.StandardError.ReadToEndAsync();
            child.WaitForExit();
            Task.WaitAll(stdout, stderr);
            if (child.ExitCode != 0)
            {
                var details = string.IsNullOrWhiteSpace(stderr.Result) ? stdout.Result : stderr.Result;
                throw new InvalidOperationException($"Мастер завершился с кодом {child.ExitCode}.\n{details.Trim()}");
            }
            return child.ExitCode;
        }
        catch (Exception error)
        {
            try
            {
                MessageBox.Show(error.Message, "Buildbook — установщик", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            catch { }
            return 1;
        }
        finally
        {
            try { Directory.Delete(tempRoot, true); } catch { }
        }
    }

    private static void Extract(string resourceName, string destination)
    {
        using var source = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName)
            ?? throw new InvalidOperationException("В установщике отсутствует встроенный компонент: " + resourceName);
        using var target = File.Create(destination);
        source.CopyTo(target);
    }

    private static string ResolvePowerShell()
    {
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        var systemPowerShell = Path.Combine(windows, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        if (File.Exists(systemPowerShell)) return systemPowerShell;
        throw new FileNotFoundException("Не найден системный Windows PowerShell, необходимый для запуска мастера.");
    }
}
