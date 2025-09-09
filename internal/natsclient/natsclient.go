package natsclient

import (
	"time"

	gnats "github.com/nats-io/nats.go"

	"ponytojas/gtfs-loader/internal/config"
)

func Connect(cfg config.Config) (*gnats.Conn, error) {
	opts := []gnats.Option{
		gnats.Name("gtfs-loader"),
		gnats.ReconnectWait(2 * time.Second),
		gnats.MaxReconnects(10),
	}

	if cfg.Token != "" {
		opts = append(opts, gnats.Token(cfg.Token))
	} else if cfg.User != "" {
		opts = append(opts, gnats.UserInfo(cfg.User, cfg.Pass))
	}

	nc, err := gnats.Connect(cfg.URL, opts...)
	if err != nil {
		return nil, err
	}
	return nc, nil
}
