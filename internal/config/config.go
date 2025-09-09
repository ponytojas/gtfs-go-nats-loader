package config

import "os"

type Config struct {
	URL        string // NATS server URL
	Subject    string // NATS subject to subscribe to
	User       string // optional basic auth user
	Pass       string // optional basic auth password
	Token      string // optional token auth
	Image      string // docker image to run for importing GTFS
	PgHost     string // Postgres host
	PgPort     string // Postgres port
	PgUser     string // Postgres user
	PgPassword string // Postgres password
	PgDatabase string // Postgres database name
	PgSSLMode  string // Postgres SSL mode
}

func Load() Config {
	url := os.Getenv("NATS_URL")
	if url == "" {
		url = "nats://localhost:4222"
	}
	subj := os.Getenv("NATS_SUBJECT")
	if subj == "" {
		subj = "gtfs.load"
	}

	return Config{
		URL:     url,
		Subject: subj,
		User:    os.Getenv("NATS_USER"),
		Pass:    os.Getenv("NATS_PASS"),
		Token:   os.Getenv("NATS_TOKEN"),
		Image: func() string {
			img := os.Getenv("GTFS_IMPORTER_IMAGE")
			if img == "" {
				img = "ghcr.io/mobidata-bw/postgis-gtfs-importer:v4"
			}
			return img
		}(),
		PgHost:     os.Getenv("PGHOST"),
		PgPort:     os.Getenv("PGPORT"),
		PgUser:     os.Getenv("PGUSER"),
		PgPassword: os.Getenv("PGPASSWORD"),
		PgDatabase: os.Getenv("PGDATABASE"),
		PgSSLMode:  os.Getenv("PGSSLMODE"),
	}
}
