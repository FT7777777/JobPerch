package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"time"
)

// HistoryEntry records one search and the jobs it found.
type HistoryEntry struct {
	ID        string         `json:"id"`
	Started   time.Time      `json:"started"`
	Finished  time.Time      `json:"finished"`
	Companies int            `json:"companies"`
	Boards    int            `json:"boards"`
	Found     int            `json:"found"`
	New       int            `json:"new"`
	Filtered  map[string]int `json:"filtered"`
	Days      int            `json:"days"`
	Types     int            `json:"types"`
	Stopped   bool           `json:"stopped"`
	Jobs      []Job          `json:"jobs,omitempty"`
	LeftOut   []LeftOut      `json:"leftOut,omitempty"`
}

const historyKeep = 30

func (s *Store) historyPath() string { return filepath.Join(s.dir, "history.json") }

// History returns past searches, newest first. With jobs=false the job lists are left out.
func (s *Store) History(jobs bool) []HistoryEntry {
	var h []HistoryEntry
	if b, err := os.ReadFile(s.historyPath()); err == nil {
		json.Unmarshal(b, &h)
	}
	if h == nil {
		h = []HistoryEntry{}
	}
	if !jobs {
		for i := range h {
			h[i].Jobs = nil
			h[i].LeftOut = nil
		}
	}
	return h
}

// AddHistory saves a finished search, keeping the latest 30.
func (s *Store) AddHistory(e HistoryEntry) {
	h := s.History(true)
	h = append([]HistoryEntry{e}, h...)
	if len(h) > historyKeep {
		h = h[:historyKeep]
	}
	writeJSON(s.historyPath(), h)
}
