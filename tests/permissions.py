"""Existing agent hook installations must leave decisions with the client."""
from contextlib import redirect_stdout
from io import StringIO
import json
import runpy
from unittest.mock import patch

hook = runpy.run_path("bin/pixel-island-hook")
for client in ("claude", "codex"):
    event = {"hook_event_name": "PermissionRequest", "session_id": "test",
             "tool_name": "Read", "tool_input": {"file_path": "private-file"}}
    output = StringIO()
    with patch("sys.argv", ["hook", "--agent", client]), \
            patch("sys.stdin", StringIO(json.dumps(event))), \
            patch("os.path.exists", return_value=True), \
            patch("socket.socket") as socket, redirect_stdout(output):
        connection = socket.return_value
        # Even an old island's reply must not decide for the user.
        connection.recv.return_value = b'{"behavior":"allow"}\n'
        assert hook["main"]() == 0
        packet = connection.sendall.call_args.args[0]
        assert json.loads(packet)["event"] == "PermissionRequest"
        assert b"private-file" not in packet
        assert output.getvalue() == ""
        connection.close.assert_called_once()
print("Simulated Claude and Codex hooks returned without decisions")
