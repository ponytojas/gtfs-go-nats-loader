package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"github.com/joho/godotenv"
	nats "github.com/nats-io/nats.go"

	"ponytojas/gtfs-loader/internal/config"
	"ponytojas/gtfs-loader/internal/natsclient"
)

type loadMsg struct {
	URL  string `json:"url"`
	CITY string `json:"city"`
}

func main() {
	_ = godotenv.Load()

	cfg := config.Load()

	conn, err := natsclient.Connect(cfg)
	if err != nil {
		log.Fatalf("nats connect: %v", err)
	}
	defer conn.Close()

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	sub, err := conn.Subscribe(cfg.Subject, func(msg *nats.Msg) {
		var m loadMsg
		if err := json.Unmarshal(msg.Data, &m); err != nil {
			log.Printf("invalid message: %v", err)
			return
		}
		if m.URL == "" {
			log.Printf("message missing url field: %s", string(msg.Data))
			return
		}

		if m.CITY == "" {
			log.Printf("message missing city field: %s", string(msg.Data))
			return
		}

		log.Printf("received GTFS for city %s url: %s", m.CITY, m.URL)

		// Run importer in background with a timeout so subscriber isn't blocked.
		go func(url, city string) {
			// 15 minute timeout for the importer run (tweakable)
			ctxRun, cancelRun := context.WithTimeout(context.Background(), 15*time.Minute)
			defer cancelRun()

			if err := runImporter(ctxRun, url, city, cfg); err != nil {
				log.Printf("importer failed for %s: %v", url, err)
			}
		}(m.URL, m.CITY)
	})
	if err != nil {
		log.Fatalf("subscribe: %v", err)
	}
	defer sub.Unsubscribe()

	log.Printf("listening on subject %s (nats %s)", cfg.Subject, cfg.URL)

	<-ctx.Done()
	log.Println("shutting down")
}

func runImporter(ctx context.Context, url string, city string, cfg config.Config) error {
	wd, err := os.Getwd()
	if err != nil {
		return fmt.Errorf("getwd: %w", err)
	}

	tmp := filepath.Join(wd, "gtfs-tmp")
	if err := os.MkdirAll(tmp, 0o755); err != nil {
		return fmt.Errorf("mkdir gtfs-tmp: %w", err)
	}

	// Build docker args. We intentionally omit -it to avoid TTY allocation issues.
	args := []string{
		"run",
		"--rm",
		"-v", fmt.Sprintf("%s:/tmp/gtfs", tmp),
		"--add-host=host.docker.internal:host-gateway",
		"-e", fmt.Sprintf("GTFS_DOWNLOAD_URL=%s", url),
		"-e", fmt.Sprintf("GTFS_IMPORTER_DB_PREFIX=%s", city),
		"-e", fmt.Sprintf("PGHOST=%s", cfg.PgHost),
		"-e", fmt.Sprintf("PGUSER=%s", cfg.PgUser),
		"-e", fmt.Sprintf("PGPASSWORD=%s", cfg.PgPassword),
		"-e", fmt.Sprintf("GTFSCLEAN_FIX_ALL=%s", "true"),
		"-e", fmt.Sprintf("GTFS_DOWNLOAD_USER_AGENT=%s", "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Mobile Safari/537.36"),
		cfg.Image,
	}

	var out bytes.Buffer
	cmd := exec.CommandContext(ctx, "docker", args...)
	cmd.Stderr = &out

	log.Printf("running importer for city=%s url=%s", city, url)
	if err := cmd.Run(); err != nil {
		// include combined output for diagnostics
		return fmt.Errorf("docker run failed: %w; output: %s", err, out.String())
	}
	log.Printf("importer completed for city=%s url=%s", city, url)

	// Cleanup tmp files.
	if err := os.RemoveAll(tmp); err != nil {
		log.Printf("warning: remove tmp: %v", err)
	}
	return nil
}
