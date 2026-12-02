package main

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"runtime"
	"syscall"
	"time"

	"github.com/Microsoft/go-winio"
	"github.com/markashook/enterprisesi/runtime-broker/internal/broker"
	"github.com/markashook/enterprisesi/runtime-broker/internal/config"
	"golang.org/x/sys/windows/svc"
)

func main() {
	configPath := flag.String("config", filepath.Join(`C:\ProgramData\EnterpriseSI\Config`, "runtime-broker.json"), "runtime broker configuration")
	console := flag.Bool("console", false, "run without the Windows service control manager")
	requestAction := flag.String("request", "", "send a request to the running broker: status, start, stop, restart, or remove")
	flag.Parse()

	cfg, err := config.Load(*configPath)
	if err != nil {
		log.Fatal(err)
	}

	if *requestAction != "" {
		if err := sendRequest(cfg.PipeName, *requestAction); err != nil {
			log.Fatal(err)
		}
		return
	}

	if *console {
		runConsole(cfg)
		return
	}

	if runtime.GOOS != "windows" {
		log.Fatal(config.ManagerServiceName + " is only supported on Windows")
	}

	err = svc.Run(config.ManagerServiceName, &windowsService{config: cfg})
	if err != nil {
		log.Fatal(err)
	}
}

func runConsole(cfg config.Config) {
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	runtimeBroker, err := broker.New(cfg)
	if err != nil {
		log.Fatal(err)
	}
	if err := runtimeBroker.Run(ctx); err != nil && ctx.Err() == nil {
		log.Fatal(err)
	}
}

func sendRequest(pipeName string, action string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	conn, err := winio.DialPipeContext(ctx, `\\.\pipe\`+pipeName)
	if err != nil {
		return err
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(20 * time.Second))

	payload, err := json.Marshal(map[string]string{"action": action})
	if err != nil {
		return err
	}
	if err := binary.Write(conn, binary.LittleEndian, uint32(len(payload))); err != nil {
		return err
	}
	if _, err := conn.Write(payload); err != nil {
		return err
	}

	var size uint32
	if err := binary.Read(conn, binary.LittleEndian, &size); err != nil {
		return err
	}
	if size == 0 || size > 64*1024 {
		return fmt.Errorf("invalid broker response size")
	}
	responsePayload := make([]byte, size)
	if _, err := io.ReadFull(conn, responsePayload); err != nil {
		return err
	}
	var response brokerResponse
	if err := json.Unmarshal(responsePayload, &response); err != nil {
		return err
	}
	if !response.OK {
		return fmt.Errorf("%s", response.Error)
	}
	encoded, err := json.MarshalIndent(response.Status, "", "  ")
	if err != nil {
		return err
	}
	fmt.Println(string(encoded))
	return nil
}

type brokerResponse struct {
	OK     bool            `json:"ok"`
	Error  string          `json:"error,omitempty"`
	Status json.RawMessage `json:"status,omitempty"`
}

type windowsService struct {
	config config.Config
}

func (s *windowsService) Execute(_ []string, requests <-chan svc.ChangeRequest, changes chan<- svc.Status) (bool, uint32) {
	const accepted = svc.AcceptStop | svc.AcceptShutdown
	changes <- svc.Status{State: svc.StartPending}

	ctx, cancel := context.WithCancel(context.Background())
	runtimeBroker, err := broker.New(s.config)
	if err != nil {
		changes <- svc.Status{State: svc.StopPending}
		return true, 1
	}

	done := make(chan error, 1)
	go func() {
		done <- runtimeBroker.Run(ctx)
	}()

	changes <- svc.Status{State: svc.Running, Accepts: accepted}

	for {
		select {
		case request := <-requests:
			switch request.Cmd {
			case svc.Interrogate:
				changes <- svc.Status{State: svc.Running, Accepts: accepted}
			case svc.Stop, svc.Shutdown:
				changes <- svc.Status{State: svc.StopPending}
				cancel()
				<-done
				changes <- svc.Status{State: svc.Stopped}
				return false, 0
			}
		case err := <-done:
			cancel()
			if err != nil {
				log.Printf("runtime broker stopped: %v", err)
				return true, 1
			}
			return false, 0
		}
	}
}

func (s *windowsService) String() string {
	return fmt.Sprintf("%s distro=%s", config.ManagerServiceName, s.config.DistroName)
}
