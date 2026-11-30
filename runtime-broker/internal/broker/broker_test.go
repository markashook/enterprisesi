package broker

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"testing"
)

func TestReadRequest(t *testing.T) {
	payload, err := json.Marshal(Request{Action: "restart"})
	if err != nil {
		t.Fatal(err)
	}
	var frame bytes.Buffer
	if err := binary.Write(&frame, binary.LittleEndian, uint32(len(payload))); err != nil {
		t.Fatal(err)
	}
	frame.Write(payload)

	request, err := readRequest(&frame)
	if err != nil {
		t.Fatal(err)
	}
	if request.Action != "restart" {
		t.Fatalf("got action %q", request.Action)
	}
}

func TestReadRequestRejectsOversizedFrame(t *testing.T) {
	var frame bytes.Buffer
	if err := binary.Write(&frame, binary.LittleEndian, uint32(64*1024+1)); err != nil {
		t.Fatal(err)
	}
	if _, err := readRequest(&frame); err == nil {
		t.Fatal("oversized frame was accepted")
	}
}
