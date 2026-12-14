package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"syscall"
	"time"
)

const appBundleName = "WFH Scout.app"

// appsDir is where the app installs itself: /Applications if it can write there, else ~/Applications.
func appsDir() string {
	if f, err := os.CreateTemp("/Applications", ".wfh-write-test-*"); err == nil {
		name := f.Name()
		f.Close()
		os.Remove(name)
		return "/Applications"
	}
	home, _ := os.UserHomeDir()
	d := filepath.Join(home, "Applications")
	os.MkdirAll(d, 0o755)
	return d
}

// runningOutsideApplications reports whether the app was opened straight from the disk image,
// the Downloads folder, or macOS's temporary "translocation" copy.
func runningOutsideApplications(bundle string) bool {
	home, _ := os.UserHomeDir()
	return strings.HasPrefix(bundle, "/Volumes/") || strings.Contains(bundle, "/AppTranslocation/") ||
		strings.HasPrefix(bundle, filepath.Join(home, "Downloads")) || strings.HasPrefix(bundle, filepath.Join(home, "Desktop"))
}

// SelfInstall copies the app into Applications (without macOS's download flag, so it never
// asks again), opens that copy and returns true. The caller should then quit.
func SelfInstall() bool {
	if runtime.GOOS != "darwin" {
		return false
	}
	bundle, err := bundlePath()
	if err != nil || !runningOutsideApplications(bundle) {
		return false
	}
	dest := filepath.Join(appsDir(), appBundleName)
	// Quit a copy that's already running from Applications, if any.
	exec.Command("/usr/bin/pkill", "-f", dest+"/Contents/MacOS/").Run()
	tmp := dest + ".installing"
	os.RemoveAll(tmp)
	if err := exec.Command("/usr/bin/ditto", bundle, tmp).Run(); err != nil {
		os.RemoveAll(tmp)
		return false
	}
	exec.Command("/usr/bin/xattr", "-dr", "com.apple.quarantine", tmp).Run()
	os.RemoveAll(dest)
	if err := os.Rename(tmp, dest); err != nil {
		os.RemoveAll(tmp)
		return false
	}
	// Open the installed copy once this one has quit, then tidy up (eject the disk image, etc.).
	cmd := exec.Command("/bin/sh", "-c", `sleep 1; /usr/bin/open "$0"`, dest)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Start()
	return true
}

var reOldDownloads = regexp.MustCompile(`(?i)^(wfh ?scout|remote job finder|remotejobfinder)([ ._-].*)?\.(dmg|zip)$|^(remote job finder|wfh scout)( \d+)?\.app$`)

// Cleanup removes leftovers: the old "Remote Job Finder" app, the WFH Scout disk image if it's
// still open, and downloaded installers (.dmg / .zip) in Downloads. Items go to the Trash.
func Cleanup() {
	if runtime.GOOS != "darwin" {
		return
	}
	bundle, _ := bundlePath()
	if bundle == "" || runningOutsideApplications(bundle) {
		return
	}
	home, _ := os.UserHomeDir()
	// Eject the installer disk if it's open.
	if entries, err := os.ReadDir("/Volumes"); err == nil {
		for _, e := range entries {
			n := strings.ToLower(e.Name())
			if strings.HasPrefix(n, "wfh_scout") || strings.HasPrefix(n, "wfh scout") {
				exec.Command("/usr/bin/hdiutil", "detach", "-quiet", filepath.Join("/Volumes", e.Name())).Run()
			}
		}
	}
	var junk []string
	for _, dir := range []string{"/Applications", filepath.Join(home, "Applications")} {
		junk = append(junk, filepath.Join(dir, "Remote Job Finder.app"))
	}
	if entries, err := os.ReadDir(filepath.Join(home, "Downloads")); err == nil {
		for _, e := range entries {
			if reOldDownloads.MatchString(e.Name()) {
				junk = append(junk, filepath.Join(home, "Downloads", e.Name()))
			}
		}
	}
	for _, p := range junk {
		if p == bundle {
			continue
		}
		if _, err := os.Lstat(p); err != nil {
			continue
		}
		moveToTrash(p)
	}
}

func moveToTrash(p string) {
	home, _ := os.UserHomeDir()
	trash := filepath.Join(home, ".Trash")
	dst := filepath.Join(trash, filepath.Base(p))
	if _, err := os.Lstat(dst); err == nil {
		ext := filepath.Ext(dst)
		dst = strings.TrimSuffix(dst, ext) + " " + time.Now().Format("15.04.05") + ext
	}
	if os.Rename(p, dst) != nil {
		os.RemoveAll(p)
	}
}
