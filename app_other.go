//go:build !darwin

package main

func NativeAvailable() bool { return false }

func RunNativeApp(pageURL string, quit func()) {}
