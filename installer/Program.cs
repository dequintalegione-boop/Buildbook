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
        Directory.CreateDirectory(tempRoot);
        try
        {
            Extract("BuildbookSetup.buildbook-setup.ps1", Path.Combine(tempRoot, "buildbook-setup.ps1"));
            Extract("BuildbookSetup.install-buildbook.ps1", Path.Combine(tempRoot, "install-buildbook.ps1"));
            Extract("BuildbookSetup.verify-buildbook-package.mjs", Path.Combine(tempRoot, "verify-buildbook-package.mjs"));
            var psi = new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "System32", "WindowsPowerShell", "v1.0", "powershell.exe"),
                Arguments = $"-NoLogo -NoProfile -ExecutionPolicy Bypass -File \"{Path.Combine(tempRoot, "buildbook-setup.ps1")}\"",
                WorkingDirectory = tempRoot,
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden
            };
            using var child = Process.Start(psi) ?? throw new InvalidOperationException("Не удалось запустить мастер Buildbook.");
            child.WaitForExit();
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
}
