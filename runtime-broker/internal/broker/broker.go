package broker

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"sync"
	"time"

	"github.com/Microsoft/go-winio"
	"github.com/markashook/enterprisesi/runtime-broker/internal/config"
	"github.com/markashook/enterprisesi/runtime-broker/internal/supervisor"
	"golang.org/x/sys/windows/svc/eventlog"
)

type Request struct {
	Action string `json:"action"`
}

type Response struct {
	OK     bool        `json:"ok"`
	Error  string      `json:"error,omitempty"`
	Status interface{} `json:"status,omitempty"`
}

type Broker struct {
	cfg        config.Config
	supervisor *supervisor.Supervisor
	mu         sync.Mutex
}

func New(cfg config.Config) (*Broker, error) {
	if cfg.PipeName == "" {
		return nil, errors.New("pipe_name is required")
	}
	return &Broker{cfg: cfg, supervisor: supervisor.New(cfg)}, nil
}

func (b *Broker) Run(ctx context.Context) error {
	eventLog, eventLogErr := eventlog.Open(config.ManagerServiceName)
	if eventLogErr == nil {
		defer eventLog.Close()
		_ = eventLog.Info(1001, config.ManagerServiceName+" broker started")
	}

	pipePath := `\\.\pipe\` + b.cfg.PipeName
	listener, err := winio.ListenPipe(pipePath, nil)
	if err != nil {
		return fmt.Errorf("listen named pipe: %w", err)
	}
	defer listener.Close()

	go func() {
		<-ctx.Done()
		listener.Close()
	}()

	go func() {
		b.mu.Lock()
		status, err := b.supervisor.Start(ctx)
		b.mu.Unlock()
		if err != nil {
			log.Printf("runtime startup failed: %v", err)
			if eventLogErr == nil {
				_ = eventLog.Error(1002, "Runtime startup failed: "+err.Error())
			}
			return
		}
		log.Printf("runtime startup completed: %+v", status)
		if eventLogErr == nil {
			apiGatewayLogs, apiGatewayLogErr := b.supervisor.ContainerLogs(ctx, b.cfg.ApiGatewayContainer, 100)
			if status.InferenceRuntimeEnabled {
				inferenceRuntimeLogs, inferenceRuntimeLogErr := b.supervisor.ContainerLogs(ctx, b.cfg.InferenceRuntimeContainer, 100)
				if inferenceRuntimeLogErr == nil {
					_ = eventLog.Info(1005, "Inference Runtime container logs:\n"+inferenceRuntimeLogs)
				} else {
					_ = eventLog.Error(1007, inferenceRuntimeLogErr.Error())
				}
			}
			if apiGatewayLogErr == nil {
				_ = eventLog.Info(1006, "API Gateway container logs:\n"+apiGatewayLogs)
			} else {
				_ = eventLog.Error(1008, apiGatewayLogErr.Error())
			}
		}
		if eventLogErr == nil && (!status.InferenceRuntimeEnabled || status.InferenceRuntimeReady) && status.ApiGatewayReady {
			_ = eventLog.Info(1003, "Runtime startup completed")
		} else if eventLogErr == nil {
			_ = eventLog.Warning(1004,
				fmt.Sprintf("Runtime readiness: network=%t distro=%t inferenceRuntimeRunning=%t inferenceRuntimeReady=%t apiGatewayRunning=%t apiGatewayReady=%t\nInference Runtime: %s\nAPI Gateway: %s",
					status.Network, status.Distro, status.InferenceRuntime, status.InferenceRuntimeReady, status.ApiGateway, status.ApiGatewayReady,
					status.InferenceRuntimeDetails, status.ApiGatewayDetails))
		}
		if status.InferenceRuntimeEnabled {
			go func() {
				_ = b.supervisor.StreamContainerLogs(ctx, b.cfg.InferenceRuntimeContainer, func(line string) {
					if eventLogErr == nil {
						if len(line) > 10000 {
							line = line[:10000]
						}
						_ = eventLog.Info(1020, "Inference Runtime: "+line)
					}
				})
			}()
		}
		_ = b.supervisor.StreamContainerLogs(ctx, b.cfg.ApiGatewayContainer, func(line string) {
			if eventLogErr == nil {
				if len(line) > 10000 {
					line = line[:10000]
				}
				_ = eventLog.Info(1021, "API Gateway: "+line)
			}
		})
	}()

	go func() {
		ticker := time.NewTicker(time.Duration(b.cfg.MonitorIntervalSec) * time.Second)
		defer ticker.Stop()
		lastInferenceRuntime := false
		lastInferenceRuntimeReady := false
		lastApiGateway := false
		lastApiGatewayReady := false
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				status, err := b.supervisor.Status(ctx)
				if err != nil {
					continue
				}
				if status.InferenceRuntime != lastInferenceRuntime {
					lastInferenceRuntime = status.InferenceRuntime
					if eventLogErr == nil {
						_ = eventLog.Info(1009, fmt.Sprintf("Inference Runtime container running=%t", status.InferenceRuntime))
					}
				}
				if status.ApiGateway != lastApiGateway {
					lastApiGateway = status.ApiGateway
					if eventLogErr == nil {
						_ = eventLog.Info(1010, fmt.Sprintf("API Gateway container running=%t", status.ApiGateway))
					}
				}
				if status.InferenceRuntimeReady != lastInferenceRuntimeReady {
					lastInferenceRuntimeReady = status.InferenceRuntimeReady
					if eventLogErr == nil {
						_ = eventLog.Info(1012, fmt.Sprintf("Inference Runtime readiness=%t", status.InferenceRuntimeReady))
					}
				}
				if status.ApiGatewayReady != lastApiGatewayReady {
					lastApiGatewayReady = status.ApiGatewayReady
					if eventLogErr == nil {
						_ = eventLog.Info(1011, fmt.Sprintf("API Gateway readiness=%t", status.ApiGatewayReady))
					}
				}
			}
		}
	}()

	for {
		conn, err := listener.Accept()
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			return err
		}
		go b.serve(ctx, conn)
	}
}

func (b *Broker) serve(ctx context.Context, conn net.Conn) {
	defer conn.Close()

	authorized, identity, err := authorizeNamedPipeClient(conn, b.cfg.AuthorizedGroup)
	if err != nil {
		writeResponse(conn, Response{Error: "client identity could not be determined"})
		return
	}
	if !authorized {
		writeResponse(conn, Response{Error: "client is not authorized"})
		return
	}

	request, err := readRequest(conn)
	if err != nil {
		writeResponse(conn, Response{Error: "invalid request"})
		return
	}

	if request.Action != "status" {
		b.mu.Lock()
		defer b.mu.Unlock()
	}

	var status interface{}
	switch request.Action {
	case "status":
		status, err = b.supervisor.Status(ctx)
	case "start", "restart":
		status, err = b.supervisor.Start(ctx)
	case "stop":
		err = b.supervisor.Stop(ctx)
	case "remove":
		err = b.supervisor.Remove(ctx)
	case "remove-distro":
		err = b.supervisor.RemoveDistro(ctx)
	default:
		err = fmt.Errorf("unknown action")
	}
	if err != nil {
		writeResponse(conn, Response{Error: err.Error()})
		return
	}
	writeResponse(conn, Response{OK: true, Status: map[string]interface{}{"identity": identity, "runtime": status}})
}

func readRequest(r io.Reader) (Request, error) {
	var size uint32
	if err := binary.Read(r, binary.LittleEndian, &size); err != nil {
		return Request{}, err
	}
	if size == 0 || size > 64*1024 {
		return Request{}, errors.New("invalid frame size")
	}
	payload := make([]byte, size)
	if _, err := io.ReadFull(r, payload); err != nil {
		return Request{}, err
	}
	var request Request
	if err := json.Unmarshal(payload, &request); err != nil {
		return Request{}, err
	}
	if request.Action == "" {
		return Request{}, errors.New("action is required")
	}
	return request, nil
}

func writeResponse(w io.Writer, response Response) {
	payload, err := json.Marshal(response)
	if err != nil {
		payload = []byte(`{"ok":false,"error":"response encoding failed"}`)
	}
	_ = binary.Write(w, binary.LittleEndian, uint32(len(payload)))
	_, _ = w.Write(payload)
}
