package main

import (
	"context"
	"sync"
	"time"
)

// Online in Slack while online in the app (Matt, 2026-12-09: "make sure that when I'm online in Uplink it shows me
// as online in slack"). The app says `active` with `on` as the person comes and goes (the app in use, and their
// status Online or Busy). While on, every workspace is told the person's presence is Slack's own (users.setPresence
// auto, which undoes an Away set by hand), and that they are active (users.setActive) now and every [activeEvery], as
// Slack's own clients do while used: Slack shows someone active while a client says so. Off, nothing more is said and
// Slack lets them go away as it does when its own app is put down; nothing is set by hand that would outlast the app.

// activeEvery is how often the person is said to be active while on: inside Slack's ten minutes before it says away.
var activeEvery = 4 * time.Minute

var (
	activeLock sync.Mutex
	activeOn   bool
	activeStop chan struct{}
)

// setActive starts or stops saying the person is active.
func setActive(on bool) {
	activeLock.Lock()
	defer activeLock.Unlock()
	if on == activeOn {
		return
	}
	activeOn = on
	if activeStop != nil {
		close(activeStop)
		activeStop = nil
	}
	if !on {
		log.Info().Msg("active: off")
		return
	}
	log.Info().Msg("active: on")
	stop := make(chan struct{})
	activeStop = stop
	go func() {
		defer guard("background")
		sayActive(true)
		t := time.NewTicker(activeEvery)
		defer t.Stop()
		for {
			select {
			case <-stop:
				return
			case <-t.C:
				sayActive(false)
			}
		}
	}()
}

// sayActive tells every workspace signed in to that the person is active, and on [first] that their presence is
// Slack's own to say.
func sayActive(first bool) {
	for _, a := range accounts() {
		ctx, cancel := context.WithTimeout(bg(), 20*time.Second)
		if first {
			if err := a.cli.SetUserPresenceContext(ctx, "auto"); err != nil {
				log.Warn().Err(err).Str("team", a.s.Team).Msg("users.setPresence")
			}
		}
		if err := a.cli.SetUserAsActiveContext(ctx); err != nil {
			log.Warn().Err(err).Str("team", a.s.Team).Msg("users.setActive")
		}
		cancel()
	}
}
