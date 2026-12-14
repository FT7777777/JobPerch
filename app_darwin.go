//go:build darwin

package main

// A real Mac app window (no browser): an AppKit window holding a WebKit view that shows the
// app's page. Closing the window quits the app. Built without cgo through purego.

import (
	"os"
	"runtime"

	"github.com/ebitengine/purego"
	"github.com/ebitengine/purego/objc"
)

func init() {
	// AppKit must run on the main thread.
	runtime.LockOSThread()
}

type cgPoint struct{ X, Y float64 }
type cgSize struct{ W, H float64 }
type cgRect struct {
	Origin cgPoint
	Size   cgSize
}

var selCache = map[string]objc.SEL{}

func sel(name string) objc.SEL {
	if s, ok := selCache[name]; ok {
		return s
	}
	s := objc.RegisterName(name)
	selCache[name] = s
	return s
}

func cls(name string) objc.ID { return objc.ID(objc.GetClass(name)) }

func nsString(s string) objc.ID {
	return cls("NSString").Send(sel("stringWithUTF8String:"), s)
}

func goString(id objc.ID) string {
	if id == 0 {
		return ""
	}
	return objc.Send[string](id, sel("UTF8String"))
}

var nativeWebView objc.ID

// NativeAvailable reports whether the app can show its own window.
func NativeAvailable() bool { return runtime.GOOS == "darwin" }

func menuItem(title, action, key string) objc.ID {
	var s objc.SEL
	if action != "" {
		s = sel(action)
	}
	return cls("NSMenuItem").Send(sel("alloc")).Send(sel("initWithTitle:action:keyEquivalent:"), nsString(title), s, nsString(key))
}

func buildMenus(app objc.ID) {
	mainMenu := cls("NSMenu").Send(sel("new"))
	add := func(title string, items ...objc.ID) {
		top := menuItem(title, "", "")
		m := cls("NSMenu").Send(sel("alloc")).Send(sel("initWithTitle:"), nsString(title))
		for _, it := range items {
			m.Send(sel("addItem:"), it)
		}
		top.Send(sel("setSubmenu:"), m)
		mainMenu.Send(sel("addItem:"), top)
	}
	sep := func() objc.ID { return cls("NSMenuItem").Send(sel("separatorItem")) }
	hideOthers := menuItem("Hide Others", "hideOtherApplications:", "h")
	hideOthers.Send(sel("setKeyEquivalentModifierMask:"), uint(1<<19|1<<20)) // option+command
	add("WFH Scout",
		menuItem("About WFH Scout", "orderFrontStandardAboutPanel:", ""), sep(),
		menuItem("Hide WFH Scout", "hide:", "h"), hideOthers, menuItem("Show All", "unhideAllApplications:", ""), sep(),
		menuItem("Quit WFH Scout", "terminate:", "q"))
	redo := menuItem("Redo", "redo:", "z")
	redo.Send(sel("setKeyEquivalentModifierMask:"), uint(1<<17|1<<20)) // shift+command
	add("Edit", menuItem("Undo", "undo:", "z"), redo, sep(),
		menuItem("Cut", "cut:", "x"), menuItem("Copy", "copy:", "c"), menuItem("Paste", "paste:", "v"), menuItem("Select All", "selectAll:", "a"))
	add("View", menuItem("Search for Jobs", "searchNow:", "r"), sep(), menuItem("Reload Window", "reload:", ""))
	add("Window", menuItem("Minimize", "performMiniaturize:", "m"), menuItem("Zoom", "performZoom:", ""), sep(), menuItem("Close", "performClose:", "w"))
	app.Send(sel("setMainMenu:"), mainMenu)
}

func openExternal(u objc.ID) {
	cls("NSWorkspace").Send(sel("sharedWorkspace")).Send(sel("openURL:"), u)
}

func isLocal(u objc.ID) bool {
	host := goString(u.Send(sel("host")))
	return host == "127.0.0.1" || host == "localhost" || host == ""
}

func registerDelegates() (objc.ID, objc.ID) {
	nsObject := objc.GetClass("NSObject")

	protos := func(names ...string) []*objc.Protocol {
		var out []*objc.Protocol
		for _, n := range names {
			if p := objc.GetProtocol(n); p != nil {
				out = append(out, p)
			}
		}
		return out
	}
	appDelegate, err := objc.RegisterClass("WFHAppDelegate", nsObject, protos("NSApplicationDelegate"), nil, []objc.MethodDef{
		{Cmd: sel("applicationShouldTerminateAfterLastWindowClosed:"), Fn: func(self objc.ID, cmd objc.SEL, app objc.ID) bool { return true }},
		{Cmd: sel("applicationWillTerminate:"), Fn: func(self objc.ID, cmd objc.SEL, n objc.ID) { onNativeQuit() }},
		// View › Search for Jobs (⌘R)
		{Cmd: sel("searchNow:"), Fn: func(self objc.ID, cmd objc.SEL, sender objc.ID) {
			if nativeSearch != nil {
				go nativeSearch()
			}
		}},
	})
	if err != nil {
		panic(err)
	}

	webDelegate, err := objc.RegisterClass("WFHWebDelegate", nsObject,
		protos("WKUIDelegate", "WKNavigationDelegate"), nil, []objc.MethodDef{
			// Links that open a new window (Apply buttons, career pages) go to the default browser.
			{Cmd: sel("webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:"),
				Fn: func(self objc.ID, cmd objc.SEL, wv, cfg, action, features objc.ID) objc.ID {
					openExternal(action.Send(sel("request")).Send(sel("URL")))
					return 0
				}},
			// Any other link that leaves the app also goes to the browser.
			{Cmd: sel("webView:decidePolicyForNavigationAction:decisionHandler:"),
				Fn: func(self objc.ID, cmd objc.SEL, wv, action objc.ID, handler objc.Block) {
					u := action.Send(sel("request")).Send(sel("URL"))
					if isLocal(u) {
						handler.Invoke(int64(1)) // allow
						return
					}
					openExternal(u)
					handler.Invoke(int64(0)) // cancel
				}},
			// <input type=file>: show the standard Mac open panel.
			{Cmd: sel("webView:runOpenPanelWithParameters:initiatingFrame:completionHandler:"),
				Fn: func(self objc.ID, cmd objc.SEL, wv, params, frame objc.ID, handler objc.Block) {
					panel := cls("NSOpenPanel").Send(sel("openPanel"))
					panel.Send(sel("setCanChooseFiles:"), true)
					panel.Send(sel("setCanChooseDirectories:"), false)
					panel.Send(sel("setAllowsMultipleSelection:"), false)
					if objc.Send[int64](panel, sel("runModal")) == 1 {
						handler.Invoke(panel.Send(sel("URLs")))
					} else {
						handler.Invoke(objc.ID(0))
					}
				}},
			{Cmd: sel("webView:runJavaScriptAlertPanelWithMessage:initiatingFrame:completionHandler:"),
				Fn: func(self objc.ID, cmd objc.SEL, wv, msg, frame objc.ID, handler objc.Block) {
					alert := cls("NSAlert").Send(sel("new"))
					alert.Send(sel("setMessageText:"), msg)
					alert.Send(sel("runModal"))
					handler.Invoke()
				}},
			{Cmd: sel("webView:runJavaScriptConfirmPanelWithMessage:initiatingFrame:completionHandler:"),
				Fn: func(self objc.ID, cmd objc.SEL, wv, msg, frame objc.ID, handler objc.Block) {
					alert := cls("NSAlert").Send(sel("new"))
					alert.Send(sel("setMessageText:"), msg)
					alert.Send(sel("addButtonWithTitle:"), nsString("OK"))
					alert.Send(sel("addButtonWithTitle:"), nsString("Cancel"))
					ok := objc.Send[int64](alert, sel("runModal")) == 1000 // NSAlertFirstButtonReturn
					if runtime.GOARCH == "amd64" {                         // BOOL is a signed char on Intel Macs
						var b int8
						if ok {
							b = 1
						}
						handler.Invoke(b)
					} else {
						handler.Invoke(ok)
					}
				}},
		})
	if err != nil {
		panic(err)
	}
	return objc.ID(appDelegate).Send(sel("new")), objc.ID(webDelegate).Send(sel("new"))
}

var onNativeQuit = func() {}

// RunNativeApp shows the app window and runs until the user quits or closes the window.
func RunNativeApp(pageURL string, quit func()) {
	onNativeQuit = quit
	if _, err := purego.Dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", purego.RTLD_NOW|purego.RTLD_GLOBAL); err != nil {
		panic(err)
	}
	if _, err := purego.Dlopen("/System/Library/Frameworks/WebKit.framework/WebKit", purego.RTLD_NOW|purego.RTLD_GLOBAL); err != nil {
		panic(err)
	}
	pool := cls("NSAutoreleasePool").Send(sel("new"))
	defer pool.Send(sel("drain"))

	app := cls("NSApplication").Send(sel("sharedApplication"))
	app.Send(sel("setActivationPolicy:"), int64(0)) // regular app: Dock icon and menu bar
	appDel, webDel := registerDelegates()
	app.Send(sel("setDelegate:"), appDel)
	buildMenus(app)

	rect := cgRect{cgPoint{0, 0}, cgSize{1240, 860}}
	const style = 1 | 2 | 4 | 8 // titled, closable, miniaturizable, resizable
	win := cls("NSWindow").Send(sel("alloc")).Send(sel("initWithContentRect:styleMask:backing:defer:"), rect, uint64(style), uint64(2), false)
	win.Send(sel("setTitle:"), nsString("WFH Scout"))
	win.Send(sel("setMinSize:"), cgSize{900, 600})
	win.Send(sel("center"))
	win.Send(sel("setFrameAutosaveName:"), nsString("WFHScoutMain"))
	win.Send(sel("setReleasedWhenClosed:"), false)

	cfg := cls("WKWebViewConfiguration").Send(sel("new"))
	wv := cls("WKWebView").Send(sel("alloc")).Send(sel("initWithFrame:configuration:"), rect, cfg)
	wv.Send(sel("setAutoresizingMask:"), uint64(2|16)) // width + height sizable
	wv.Send(sel("setUIDelegate:"), webDel)
	wv.Send(sel("setNavigationDelegate:"), webDel)
	nativeWebView = wv
	win.Send(sel("setContentView:"), wv)

	nsurl := cls("NSURL").Send(sel("URLWithString:"), nsString(pageURL))
	wv.Send(sel("loadRequest:"), cls("NSURLRequest").Send(sel("requestWithURL:"), nsurl))

	win.Send(sel("makeKeyAndOrderFront:"), objc.ID(0))
	app.Send(sel("activateIgnoringOtherApps:"), true)
	app.Send(sel("run"))
	quit()
	os.Exit(0)
}
