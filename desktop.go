package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
)

const agentLabel = "com.fahad.wfhscout.autosearch"

// oldAgentLabel is the automatic-search job from before the app was renamed.
const oldAgentLabel = "com.fahad.remotejobfinder.autosearch"

// MigrateSchedule removes the old app's automatic-search job and, if searches were on,
// sets them up again for this app.
func MigrateSchedule(mode, at string) {
	if runtime.GOOS != "darwin" {
		return
	}
	home, _ := os.UserHomeDir()
	old := filepath.Join(home, "Library", "LaunchAgents", oldAgentLabel+".plist")
	if _, err := os.Stat(old); err != nil {
		return
	}
	exec.Command("/bin/launchctl", "bootout", "gui/"+strconv.Itoa(os.Getuid())+"/"+oldAgentLabel).Run()
	os.Remove(old)
	if mode != "" && mode != "off" {
		SetSchedule(mode, at)
	}
}

// notify shows a macOS notification.
func notify(title, body string) {
	if runtime.GOOS != "darwin" {
		return
	}
	q := func(s string) string { return strings.ReplaceAll(strings.ReplaceAll(s, `\`, `\\`), `"`, `\"`) }
	exec.Command("/usr/bin/osascript", "-e", fmt.Sprintf(`display notification "%s" with title "%s" sound name "Glass"`, q(body), q(title))).Run()
}

var appWindowBrowsers = []string{"Google Chrome", "Microsoft Edge", "Brave Browser", "Chromium", "Arc", "Vivaldi"}

// openWindow opens the app page. With own=true it uses a Chromium-based browser's "app window"
// (no tabs or address bar) so it looks and feels like a normal Mac app; otherwise the default browser.
func openWindow(u string, own bool) {
	if runtime.GOOS != "darwin" {
		openBrowser(u)
		return
	}
	if own {
		for _, b := range appWindowBrowsers {
			for _, dir := range []string{"/Applications", filepath.Join(os.Getenv("HOME"), "Applications")} {
				if _, err := os.Stat(filepath.Join(dir, b+".app")); err == nil {
					if exec.Command("/usr/bin/open", "-na", b, "--args", "--app="+u, "--window-size=1260,900").Run() == nil {
						return
					}
				}
			}
		}
	}
	openBrowser(u)
}

func agentPath() string {
	home, _ := os.UserHomeDir()
	return filepath.Join(home, "Library", "LaunchAgents", agentLabel+".plist")
}

// SetSchedule turns automatic searches on or off by writing a macOS LaunchAgent.
// mode: off | daily | twice | every4 ; at: "HH:MM".
func SetSchedule(mode, at string) error {
	if runtime.GOOS != "darwin" {
		return fmt.Errorf("automatic searches only work on a Mac")
	}
	uid := strconv.Itoa(os.Getuid())
	exec.Command("/bin/launchctl", "bootout", "gui/"+uid+"/"+agentLabel).Run()
	os.Remove(agentPath())
	if mode == "" || mode == "off" {
		return nil
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	exe, _ = filepath.EvalSymlinks(exe)
	h, m := 8, 0
	fmt.Sscanf(at, "%d:%d", &h, &m)
	when := ""
	cal := func(hh int) string {
		return fmt.Sprintf("<dict><key>Hour</key><integer>%d</integer><key>Minute</key><integer>%d</integer></dict>", hh%24, m)
	}
	switch mode {
	case "daily":
		when = "<key>StartCalendarInterval</key><array>" + cal(h) + "</array>"
	case "twice":
		when = "<key>StartCalendarInterval</key><array>" + cal(h) + cal(h+9) + "</array>"
	case "every4":
		when = "<key>StartInterval</key><integer>14400</integer>"
	default:
		return fmt.Errorf("unknown schedule")
	}
	esc := func(s string) string {
		return strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;").Replace(s)
	}
	plist := `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
 <key>Label</key><string>` + agentLabel + `</string>
 <key>ProgramArguments</key><array><string>` + esc(exe) + `</string><string>--auto-search</string></array>
 ` + when + `
 <key>RunAtLoad</key><false/>
 <key>ProcessType</key><string>Background</string>
</dict></plist>
`
	os.MkdirAll(filepath.Dir(agentPath()), 0o755)
	if err := os.WriteFile(agentPath(), []byte(plist), 0o644); err != nil {
		return err
	}
	if out, err := exec.Command("/bin/launchctl", "bootstrap", "gui/"+uid, agentPath()).CombinedOutput(); err != nil {
		return fmt.Errorf("macOS didn't accept the schedule: %s", strings.TrimSpace(string(out)))
	}
	return nil
}
