package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"runtime"
	"strconv"
	"strings"
	"syscall"
)

func main() {
	initEnv()
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "użycie: kstore-backend <komenda> [argumenty] [--refresh]")
		fmt.Fprintln(os.Stderr, "komendy: version|distro|native|status|catalog|collections|search|search-all|discover|games|featured|installed|updates|details|launch|launchable|theme|cleanup-info|cleanup|backup-export|backup-import|self-check|self-update|gh-assets|gh-deb|gh-install|gh-update|github-install|github-update|appimage-install|appimage-update|appimage-remove|appimage-add|flatpak-install|file-install|deb-build|remove-entry|local-files|pick-file|icons|cache-stats|clear-cache|diagnostics|pacman|yay|download|enqueue|cancel|cancel-queued|retry|clear|worker|root-helper")
		os.Exit(2)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	cmd := os.Args[1]
	rawArgs := os.Args[2:]
	force := false
	args := rawArgs
	if cmd != "pacman" && cmd != "yay" && cmd != "native" && cmd != "enqueue" && cmd != "icons" {
		force, args = parseFlags(rawArgs)
	}
	arg := func(i int) string {
		if i < len(args) {
			return args[i]
		}
		return ""
	}

	var res any
	var err error
	jsonOut := false
	switch cmd {
	case "version":
		jsonOut = true
		res = map[string]any{
			"version":   kstoreVersion,
			"backend":   "go",
			"goVersion": runtime.Version(),
			"os":        runtime.GOOS,
			"arch":      runtime.GOARCH,
			"repo":      selfRepo,
		}
	case "distro":
		jsonOut = true
		res = detectDistro()
	case "native":
		err = cmdNative(args)
	case "status":
		jsonOut = true
		res = cmdStatus()
	case "catalog":
		jsonOut = true
		res = cmdCatalog(force)
	case "collections":
		jsonOut = true
		res = cmdCollections(force)
	case "search":
		jsonOut = true
		res, err = cmdSearch(arg(0), strings.Join(args[min(1, len(args)):], " "))
	case "search-all":
		jsonOut = true
		res = cmdSearchAll(strings.Join(args, " "))
	case "discover":
		jsonOut = true
		res = cmdDiscover()
	case "games":
		jsonOut = true
		res = cmdGames(force)
	case "featured":
		jsonOut = true
		res = cmdFeatured(force)
	case "installed":
		jsonOut = true
		res = cmdInstalled()
	case "updates":
		jsonOut = true
		if arg(0) == "all" {
			res = cmdUpdatesAll(force)
		} else {
			res = cmdUpdates(arg(0), force)
		}
	case "details":
		jsonOut = true
		res = cmdDetails(arg(0), arg(1))
	case "launch":
		jsonOut = true
		res = cmdLaunch(arg(0), arg(1))
	case "launchable":
		jsonOut = true
		res = cmdLaunchable(arg(0), arg(1))
	case "theme":
		jsonOut = true
		res, err = cmdTheme(arg(0), arg(1))
	case "cleanup-info":
		jsonOut = true
		res = cmdCleanupInfo()
	case "cleanup":
		err = cmdCleanup(arg(0))
	case "backup-export":
		jsonOut = true
		res, err = cmdBackupExport(arg(0), arg(1) == "with-settings")
	case "backup-import":
		jsonOut = true
		res, err = cmdBackupImport(arg(0))
	case "self-check":
		jsonOut = true
		cur := arg(0)
		if cur == "" {
			cur = kstoreVersion
		}
		res = cmdSelfCheck(cur, selfRepo)
	case "self-update":
		err = cmdSelfUpdate()
	case "gh-assets":
		jsonOut = true
		res, err = cmdGhAssets(arg(0))
	case "gh-deb":
		err = ghDeb(arg(0))
	case "gh-install":
		err = ghInstallAny(arg(0), arg(1), false)
	case "gh-update":
		err = ghInstallAny(arg(0), "", true)
	case "github-install":
		err = githubInstall(arg(0), false)
	case "github-update":
		err = githubInstall(arg(0), true)
	case "appimage-install":
		err = appimageInstall(arg(0), false)
	case "appimage-update":
		err = appimageInstall(arg(0), true)
	case "appimage-remove":
		err = appimageRemove(arg(0))
	case "appimage-add":
		err = appimageAddLocal(arg(0))
	case "flatpak-install":
		err = cmdFlatpakInstall(arg(0))
	case "file-install":
		err = installFile(arg(0), "", nil)
	case "deb-build":
		err = debBuild(arg(0))
	case "remove-entry":
		err = genericRemove(arg(0))
	case "local-files":
		jsonOut = true
		res = localFiles()
	case "pick-file":
		jsonOut = true
		res, err = pickFile()
	case "icons":
		cmdIcons(args)
		return
	case "cache-stats":
		jsonOut = true
		res = cmdCacheStats()
	case "clear-cache":
		jsonOut = true
		res = cmdClearCache(arg(0))
	case "diagnostics":
		jsonOut = true
		res = cmdDiagnostics()
	case "pacman":
		err = cmdPacman(args)
	case "yay":
		err = cmdYay(args)
	case "download":
		hint, _ := strconv.ParseInt(arg(2), 10, 64)
		err = Download(ctx, arg(0), arg(1), hint)
	case "enqueue":
		jsonOut = true
		res, err = cmdEnqueue(arg(0))
	case "cancel":
		jsonOut = true
		res, err = cmdCancel(arg(0))
	case "cancel-queued":
		jsonOut = true
		res, err = cmdCancelQueued()
	case "retry":
		jsonOut = true
		res, err = cmdRetry(arg(0))
	case "clear":
		jsonOut = true
		res, err = cmdClear()
	case "worker":
		cmdWorker()
		return
	case "root-helper":
		rootHelper()
		return
	default:
		err = fmt.Errorf("nieznane polecenie: %s", cmd)
	}

	if err != nil {
		if jsonOut {
			if cmd == "search" {
				outJSON([]map[string]any{{"error": err.Error()}})
			} else {
				outJSON(map[string]any{"ok": false, "error": err.Error()})
			}
		} else {
			fmt.Println("BŁĄD:", err)
		}
		os.Exit(1)
	}
	if res != nil {
		outJSON(res)
	}
}
