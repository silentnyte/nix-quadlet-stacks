import datetime

machine.wait_for_unit("multi-user.target")
machine.wait_for_unit("home-manager-ci.service")
machine.succeed("loginctl enable-linger ci")
machine.wait_until_succeeds("test -S /run/user/1000/systemd/private")

# Ensure quadlet generator sees Home Manager files, podman.socket is listening for socket-proxy,
# and trigger sockets.target / default.target non-blocking so check.sh handles timeouts & diagnostics.
machine.succeed(
    "su ci -c 'XDG_RUNTIME_DIR=/run/user/1000 systemctl --user daemon-reload && "
    "XDG_RUNTIME_DIR=/run/user/1000 systemctl --user start podman.socket && "
    "XDG_RUNTIME_DIR=/run/user/1000 systemctl --user start --no-block sockets.target default.target'"
)

(status, output) = machine.execute(
    "su ci -c 'XDG_RUNTIME_DIR=/run/user/1000 /etc/hm-stacks-test/check.sh'",
    timeout=datetime.timedelta(seconds=CHECK_TIMEOUT),
)
print(output)
if status != 0:
    raise Exception(f"integration check failed with exit code {status}")
