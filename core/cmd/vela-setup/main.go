package main

import (
	"archive/zip"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"
)

func main() {
	installDirFlag := flag.String("dir", "", "Target installation directory")
	silent := flag.Bool("silent", false, "Install silently without prompts")
	uninstall := flag.Bool("uninstall", false, "Uninstall Vela VPN")
	flag.Parse()

	if *uninstall {
		if err := runUninstall(*installDirFlag, *silent); err != nil {
			showMessage("Vela VPN Uninstall", err.Error(), 0x10, *silent)
			os.Exit(1)
		}
		showMessage("Vela VPN", "Vela VPN has been uninstalled.", 0x40, *silent)
		return
	}

	targetDir := *installDirFlag
	if targetDir == "" {
		localAppData := os.Getenv("LOCALAPPDATA")
		if localAppData == "" {
			localAppData, _ = os.UserCacheDir()
		}
		targetDir = filepath.Join(localAppData, "VelaVPN")
	}

	exePath, err := os.Executable()
	if err != nil {
		showMessage("Vela VPN Setup", err.Error(), 0x10, *silent)
		os.Exit(1)
	}

	if err := extractAttachedZip(exePath, targetDir); err != nil {
		showMessage("Vela VPN Setup Error", fmt.Sprintf("Failed to install:\n%v", err), 0x10, *silent)
		os.Exit(1)
	}

	mainExe := filepath.Join(targetDir, "vela_vpn.exe")
	_ = createShortcutsAndUninstall(targetDir, mainExe, exePath)

	if !*silent {
		res := showMessage(
			"Vela VPN Setup",
			"Vela VPN installed successfully!\n\nLaunch Vela VPN now?",
			0x24, // MB_YESNO | MB_ICONQUESTION
			false,
		)
		const idYes = 6
		if res == idYes {
			_ = exec.Command(mainExe).Start()
		}
	}
}

func extractAttachedZip(archivePath, targetDir string) error {
	f, err := os.Open(archivePath)
	if err != nil {
		return err
	}
	defer f.Close()

	stat, err := f.Stat()
	if err != nil {
		return err
	}

	zr, err := zip.NewReader(f, stat.Size())
	if err != nil {
		return fmt.Errorf("read installer payload: %w", err)
	}

	if err := os.MkdirAll(targetDir, 0o755); err != nil {
		return err
	}
	cleanRoot := filepath.Clean(targetDir) + string(os.PathSeparator)

	for _, zf := range zr.File {
		rel := filepath.FromSlash(zf.Name)
		dest := filepath.Clean(filepath.Join(targetDir, rel))
		if !strings.HasPrefix(dest+string(os.PathSeparator), cleanRoot) && dest != filepath.Clean(targetDir) {
			return fmt.Errorf("unsafe archive path: %s", zf.Name)
		}
		if zf.FileInfo().IsDir() {
			if err := os.MkdirAll(dest, 0o755); err != nil {
				return err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
			return err
		}
		rc, err := zf.Open()
		if err != nil {
			return err
		}
		out, err := os.OpenFile(dest, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o755)
		if err != nil {
			_ = rc.Close()
			return err
		}
		_, copyErr := io.Copy(out, rc)
		closeOutErr := out.Close()
		_ = rc.Close()
		if copyErr != nil {
			return copyErr
		}
		if closeOutErr != nil {
			return closeOutErr
		}
	}
	return nil
}

func createShortcutsAndUninstall(installDir, mainExe, installerExe string) error {
	appData := os.Getenv("APPDATA")
	userProfile := os.Getenv("USERPROFILE")
	startMenuLnk := filepath.Join(appData, "Microsoft", "Windows", "Start Menu", "Programs", "Vela VPN.lnk")
	desktopLnk := filepath.Join(userProfile, "Desktop", "Vela VPN.lnk")
	uninstallerCopy := filepath.Join(installDir, "vela-uninstaller.exe")
	_ = copyFile(installerExe, uninstallerCopy)

	script := fmt.Sprintf(`
$ws = New-Object -ComObject WScript.Shell
foreach ($lnkPath in @('%s', '%s')) {
  $dir = Split-Path -Parent $lnkPath
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $sc = $ws.CreateShortcut($lnkPath)
  $sc.TargetPath = '%s'
  $sc.WorkingDirectory = '%s'
  $sc.IconLocation = '%s,0'
  $sc.Save()
}
$regPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\VelaVPN'
New-Item -Path $regPath -Force | Out-Null
Set-ItemProperty -Path $regPath -Name 'DisplayName' -Value 'Vela VPN'
Set-ItemProperty -Path $regPath -Name 'DisplayVersion' -Value '1.0.0'
Set-ItemProperty -Path $regPath -Name 'Publisher' -Value 'Vela VPN'
Set-ItemProperty -Path $regPath -Name 'InstallLocation' -Value '%s'
Set-ItemProperty -Path $regPath -Name 'DisplayIcon' -Value '%s,0'
Set-ItemProperty -Path $regPath -Name 'UninstallString' -Value '"%s" --uninstall --dir "%s"'
`,
		escapePS(startMenuLnk),
		escapePS(desktopLnk),
		escapePS(mainExe),
		escapePS(installDir),
		escapePS(mainExe),
		escapePS(installDir),
		escapePS(mainExe),
		escapePS(uninstallerCopy),
		escapePS(installDir),
	)

	cmd := exec.Command("powershell", "-NoProfile", "-WindowStyle", "Hidden", "-Command", script)
	return cmd.Run()
}

func runUninstall(installDir string, silent bool) error {
	if installDir == "" {
		localAppData := os.Getenv("LOCALAPPDATA")
		installDir = filepath.Join(localAppData, "VelaVPN")
	}
	_ = exec.Command("taskkill", "/F", "/IM", "vela_vpn.exe").Run()
	_ = exec.Command("taskkill", "/F", "/IM", "vela-core.exe").Run()
	_ = exec.Command("taskkill", "/F", "/IM", "sing-box.exe").Run()

	appData := os.Getenv("APPDATA")
	userProfile := os.Getenv("USERPROFILE")
	_ = os.Remove(filepath.Join(appData, "Microsoft", "Windows", "Start Menu", "Programs", "Vela VPN.lnk"))
	_ = os.Remove(filepath.Join(userProfile, "Desktop", "Vela VPN.lnk"))

	_ = exec.Command("powershell", "-NoProfile", "-WindowStyle", "Hidden", "-Command",
		`Remove-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\VelaVPN' -Force -ErrorAction SilentlyContinue`,
	).Run()

	if entries, err := os.ReadDir(installDir); err == nil {
		for _, e := range entries {
			if e.Name() == "vela-uninstaller.exe" {
				continue
			}
			_ = os.RemoveAll(filepath.Join(installDir, e.Name()))
		}
	}
	return nil
}

func escapePS(s string) string {
	return strings.ReplaceAll(s, "'", "''")
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()
	_, err = io.Copy(out, in)
	return err
}

func showMessage(title, text string, flags uint32, silent bool) int {
	if silent {
		return 0
	}
	user32 := syscall.NewLazyDLL("user32.dll")
	proc := user32.NewProc("MessageBoxW")
	tPtr, _ := syscall.UTF16PtrFromString(title)
	mPtr, _ := syscall.UTF16PtrFromString(text)
	ret, _, _ := proc.Call(
		0,
		uintptr(unsafe.Pointer(mPtr)),
		uintptr(unsafe.Pointer(tPtr)),
		uintptr(flags),
	)
	return int(ret)
}
