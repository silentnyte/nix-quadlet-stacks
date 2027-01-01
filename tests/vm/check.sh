#!/usr/bin/env bash
# Verifies rootless Quadlet units (pods, containers, sockets), stability, Traefik API,
# and HTTP health endpoints inside the NixOS integration test VM.
set -uo pipefail

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/1000}"
export PATH="${HOME}/.nix-profile/bin:/run/wrappers/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin:${PATH:-}"

EXPECTED_UNITS_FILE="/etc/hm-stacks-test/expected-units"
EXPECTED_SOCKETS_FILE="/etc/hm-stacks-test/expected-sockets"
PROBES_FILE="/etc/hm-stacks-test/probes"
BACKUPS_FILE="/etc/hm-stacks-test/backups"
OWNERSHIP_EXCLUDE_FILE="/etc/hm-stacks-test/ownership-exclude"
EXPECTED_FAILURES_FILE="/etc/hm-stacks-test/expected-failures"
CHECK_CONF_FILE="${HM_STACKS_TEST_CONF:-/etc/hm-stacks-test/check.conf}"

# shellcheck source=/dev/null
[ -f "$CHECK_CONF_FILE" ] && . "$CHECK_CONF_FILE"

WAIT_TIMEOUT="${WAIT_TIMEOUT:-600}"
STABILITY_GRACE="${STABILITY_GRACE:-30}"
URL_TIMEOUT="${URL_TIMEOUT:-60}"
VM_ADDRESS="${VM_ADDRESS:-192.0.2.1}"
TRAEFIK_ENABLED="${TRAEFIK_ENABLED:-false}"
CHECK_URLS="${CHECK_URLS:-true}"
CHECK_OWNERSHIP="${CHECK_OWNERSHIP:-true}"
EXPECTED_UID="${EXPECTED_UID:-1000}"
EXPECTED_GID="${EXPECTED_GID:-100}"
STACKS_DATA_DIR="${STACKS_DATA_DIR:-/home/ci/stacks/data}"
STACKS_CONFIG_DIR="${STACKS_CONFIG_DIR:-/home/ci/stacks/config}"
COLLECT_ALL_FAILURES="${COLLECT_ALL_FAILURES:-false}"
FAILURES=()

log() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }

dump_diagnostics() {
  local failing_unit="${1:-}"
  log "=== DIAGNOSTICS ==="
  log "--- Failed user units ---"
  timeout 10 systemctl --user list-units --state=failed --no-pager || true
  log "--- Podman containers ---"
  timeout 10 podman ps -a --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" || true
  log "--- Podman pods ---"
  timeout 10 podman pod ps || true

  if [ -n "$failing_unit" ]; then
    log "--- Status & journal for ${failing_unit} ---"
    timeout 10 systemctl --user status "$failing_unit" --no-pager || true
    timeout 10 journalctl --user -u "$failing_unit" -n 150 --no-pager || true

    local container_name="${failing_unit%.service}"
    if timeout 10 podman container exists "$container_name" 2>/dev/null; then
      log "--- Health state for container ${container_name} ---"
      timeout 10 podman inspect --format '{{json .State.Health}}' "$container_name" || true
    fi
  fi

  for dep in wait-for-dns.service wait-for-auth.service wait-for-crowdsec.service traefik.service lldap.service authelia-main.service; do
    if [ "$dep" != "$failing_unit" ] && systemctl --user list-unit-files "$dep" >/dev/null 2>&1; then
      local dep_state
      dep_state="$(timeout 5 systemctl --user show -p ActiveState --value "$dep" 2>/dev/null || true)"
      if [ "$dep_state" = "failed" ] || [ "$dep_state" = "activating" ]; then
        log "--- Dependency unit ${dep} (state=${dep_state}) ---"
        timeout 10 journalctl --user -u "$dep" -n 60 --no-pager || true
      fi
    fi
  done
}

fail() {
  log "FAIL: $*"
  FAILURES+=("$*")
  if [ "$COLLECT_ALL_FAILURES" != "true" ]; then
    exit 1
  fi
}

wait_for_unit() {
  local unit="$1"
  local expected_substate="${2:-running}"
  local timeout="${3:-$WAIT_TIMEOUT}"

  log "waiting for ${unit} (${expected_substate}) with ${timeout}s remaining"
  # shellcheck disable=SC2016
  timeout "$timeout" bash -c '
    while :; do
      state="$(systemctl --user show -p ActiveState --value "$1")"
      substate="$(systemctl --user show -p SubState --value "$1")"
      load="$(systemctl --user show -p LoadState --value "$1")"
      [ -n "$state" ] || { echo "unit $1 does not exist" >&2; exit 1; }
      [ "$load" = "not-found" ] && { echo "unit $1 does not exist" >&2; exit 1; }
      if [ "$state" = "active" ]; then
        case ",$2," in
          *",$substate,"*) exit 0 ;;
        esac
      fi
      [ "$state" = "failed" ] && { echo "unit $1 reached failed state" >&2; exit 1; }
      sleep 3
    done
  ' _ "$unit" "$expected_substate" || {
    log "=== ${unit} did not become active (${expected_substate}) within ${timeout}s ==="
    dump_diagnostics "$unit"
    fail "unit ${unit} not active (${expected_substate})"
    return 1
  }
  log "unit ${unit} is active (${expected_substate})"
}

[ -f "$EXPECTED_UNITS_FILE" ] || fail "expected units file ${EXPECTED_UNITS_FILE} missing"
[ -f "$EXPECTED_SOCKETS_FILE" ] || fail "expected sockets file ${EXPECTED_SOCKETS_FILE} missing"
[ -f "$PROBES_FILE" ] || fail "probes file ${PROBES_FILE} missing"
[ -f "$BACKUPS_FILE" ] || fail "backups file ${BACKUPS_FILE} missing"

mapfile -t SOCKETS < <(grep -v '^[[:space:]]*$' "$EXPECTED_SOCKETS_FILE" || true)
mapfile -t UNITS < <(grep -v '^[[:space:]]*$' "$EXPECTED_UNITS_FILE" || true)
mapfile -t PROBES < <(grep -v '^[[:space:]]*$' "$PROBES_FILE" || true)
mapfile -t BACKUPS < <(grep -v '^[[:space:]]*$' "$BACKUPS_FILE" || true)
EXPECTED_FAILURES=()
if [ -f "$EXPECTED_FAILURES_FILE" ]; then
  mapfile -t EXPECTED_FAILURES < <(grep -v '^[[:space:]]*$' "$EXPECTED_FAILURES_FILE" || true)
fi

START_TS="$(date +%s)"

# 1. Verify expected socket units are listening
for sock in "${SOCKETS[@]}"; do
  remaining=$(( WAIT_TIMEOUT - ($(date +%s) - START_TS) ))
  if [ "$remaining" -le 0 ]; then
    dump_diagnostics "$sock"
    fail "timeout waiting for socket ${sock}"
    continue
  fi
  wait_for_unit "$sock" "listening,running" "$remaining"
done

# 2. Verify all expected pod and container service units reach active (running)
if [ "${#UNITS[@]}" -eq 0 ]; then
  log "no expected units configured, skipping unit checks"
  STABILITY_GRACE=0
  URL_TIMEOUT="$WAIT_TIMEOUT"
else
  log "checking ${#UNITS[@]} service unit(s): $(printf '%s ' "${UNITS[@]}")"
fi

ACTIVE_UNITS=()
for unit in "${UNITS[@]}"; do
  remaining=$(( WAIT_TIMEOUT - ($(date +%s) - START_TS) ))
  if [ "$remaining" -le 0 ]; then
    dump_diagnostics "$unit"
    fail "global ${WAIT_TIMEOUT}s timeout exceeded waiting for ${unit}"
    continue
  fi
  if wait_for_unit "$unit" "running" "$remaining"; then
    ACTIVE_UNITS+=("$unit")
  fi
done

# 3. Verify no user units (including oneshot readiness/provisioning units) failed
failed_units="$(systemctl --user list-units --state=failed --no-legend --plain | awk '{print $1}' || true)"
if [ -n "$failed_units" ]; then
  log "=== unexpected failed user units: ${failed_units} ==="
  dump_diagnostics "$(printf '%s\n' "$failed_units" | head -n1)"
  fail "failed user units detected: ${failed_units}"
fi

# 4. Stability grace period: verify running units stay active (running) with zero new restarts
if [ "${#ACTIVE_UNITS[@]}" -gt 0 ] && [ "$STABILITY_GRACE" -gt 0 ]; then
  declare -A BASELINE_RESTARTS
  for unit in "${ACTIVE_UNITS[@]}"; do
    BASELINE_RESTARTS["$unit"]="$(systemctl --user show -p NRestarts --value "$unit")"
  done

  log "waiting ${STABILITY_GRACE}s stability grace period..."
  sleep "$STABILITY_GRACE"

  for unit in "${ACTIVE_UNITS[@]}"; do
    state="$(systemctl --user show -p ActiveState --value "$unit")"
    substate="$(systemctl --user show -p SubState --value "$unit")"
    restarts="$(systemctl --user show -p NRestarts --value "$unit")"
    baseline="${BASELINE_RESTARTS["$unit"]}"
    if [ "$state" != "active" ] || [ "$substate" != "running" ] || [ "$restarts" != "$baseline" ]; then
      dump_diagnostics "$unit"
      fail "unit ${unit} unstable after ${STABILITY_GRACE}s grace (state=${state}, substate=${substate}, restarts=${restarts}, baseline=${baseline})"
    fi
    log "unit ${unit} stable: active (running), ${restarts} restarts"
  done
fi

# Helper: execute curl inside a container's network namespace (or directly for host-networked containers)
curl_in_container_netns() {
  local container="$1"
  shift
  local net_mode
  net_mode="$(podman inspect --format '{{.HostConfig.NetworkMode}}' "$container" 2>/dev/null || true)"
  if [ "$net_mode" = "host" ]; then
    curl "$@"
    return $?
  fi
  local pid
  pid="$(podman inspect --format '{{.State.Pid}}' "$container" 2>/dev/null || true)"
  if [ -z "$pid" ] || [ "$pid" = "0" ]; then
    printf '000 container pid unavailable\n'
    return 0
  fi
  podman unshare nsenter -t "$pid" -n curl "$@"
}

# Helper: check whether an HTTP status code is acceptable (2xx, 3xx, 401, or extra codes)
is_code_allowed() {
  local code="$1"
  local extra_csv="$2"
  case "$code" in
    2[0-9][0-9]|3[0-9][0-9]|401) return 0 ;;
  esac
  if [ "$extra_csv" != "-" ] && [ -n "$extra_csv" ]; then
    case ",${extra_csv}," in
      *",${code},"*) return 0 ;;
    esac
  fi
  return 1
}

# 5. Traefik internal API check (works even when Authelia protects the external dashboard)
if [ "$CHECK_URLS" = "true" ] && [ "$TRAEFIK_ENABLED" = "true" ]; then
  log "checking Traefik internal API (:8082/api/overview)"
  DEADLINE=$(( $(date +%s) + URL_TIMEOUT ))
  while :; do
    overview="$(curl_in_container_netns traefik -fsS --max-time 5 http://127.0.0.1:8082/api/overview 2>/dev/null || true)"
    if [ -n "$overview" ]; then
      r_err="$(printf '%s' "$overview" | jq -r '.http.routers.errors // 0')"
      s_err="$(printf '%s' "$overview" | jq -r '.http.services.errors // 0')"
      if [ "$r_err" = "0" ] && [ "$s_err" = "0" ]; then
        log "Traefik API healthy (routers.errors=0, services.errors=0)"
        break
      fi
      log "Traefik API reports errors (routers.errors=${r_err}, services.errors=${s_err}); retrying..."
    fi
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      dump_diagnostics "traefik.service"
      fail "Traefik internal API overview check failed (overview=${overview:-empty})"
      break
    fi
    sleep 3
  done
fi

# 6. HTTP health probes
if [ "$CHECK_URLS" = "true" ] && [ "${#PROBES[@]}" -gt 0 ]; then
  DEADLINE=$(( $(date +%s) + URL_TIMEOUT ))
  for entry in "${PROBES[@]}"; do
    read -r mode container target health_path service_ref extra_codes <<< "$entry"

    if [ "$mode" = "traefik" ]; then
      # Verify the service is registered in Traefik's internal API first
      while :; do
        read -r api_code api_err < <(curl_in_container_netns traefik -s -o /dev/null --max-time 5 \
          -w '%{http_code} %{errormsg}\n' "http://127.0.0.1:8082/api/http/services/${service_ref}" 2>/dev/null || echo "000 exec_failed")
        [ "$api_code" = "200" ] && break
        if [ "$(date +%s)" -ge "$DEADLINE" ]; then
          dump_diagnostics "${container}.service"
          fail "${container}: Traefik service '${service_ref}' not registered (HTTP ${api_code}${api_err:+, ${api_err}})"
          break
        fi
        sleep 3
      done
      log "${container}: Traefik service '${service_ref}' registered"

      # Probe via Traefik HTTPS entrypoint on VM_ADDRESS
      while :; do
        read -r code err < <(curl -ks -o /dev/null --max-time 5 --connect-to "::${VM_ADDRESS}:" \
          -w '%{http_code} %{errormsg}\n' "$target" 2>/dev/null || echo "000 curl_failed")
        if is_code_allowed "$code" "$extra_codes"; then
          log "${container}: ${target} answered with HTTP ${code}"
          break
        fi
        # Retry transient startup/gateway statuses; fail fast on unexpected 4xx/500 once deadline hits
        if [ "$(date +%s)" -ge "$DEADLINE" ]; then
          dump_diagnostics "${container}.service"
          fail "${container}: ${target} returned unexpected HTTP ${code}${err:+, ${err}}"
          break
        fi
        sleep 3
      done
    elif [ "$mode" = "internal" ]; then
      local_url="http://127.0.0.1:${target}${health_path}"
      while :; do
        read -r code err < <(curl_in_container_netns "$container" -ks -o /dev/null --max-time 5 \
          -w '%{http_code} %{errormsg}\n' "$local_url" 2>/dev/null || echo "000 exec_failed")
        if is_code_allowed "$code" "$extra_codes"; then
          log "${container}: internal ${local_url} answered with HTTP ${code}"
          break
        fi
        if [ "$(date +%s)" -ge "$DEADLINE" ]; then
          dump_diagnostics "${container}.service"
          fail "${container}: internal ${local_url} returned unexpected HTTP ${code}${err:+, ${err}}"
          break
        fi
        sleep 3
      done
    fi
  done
fi

# 7. Backup-ext host readability & database dump verification
if [ "${#BACKUPS[@]}" -gt 0 ]; then
  shopt -s nullglob
  for entry in "${BACKUPS[@]}"; do
    read -r btype container target <<< "$entry"
    if [ "$btype" = "sqlite" ]; then
      # Expand glob pattern; verify every existing database file is readable by host user `ci`
      # (catches subuid/0600 ownership leaks that break host-side BorgBackup/sqlite3 dumps).
      # shellcheck disable=SC2206
      matched=( $target )
      if [ "${#matched[@]}" -eq 0 ]; then
        log "${container}: sqlite backup path '${target}' not yet created (lazy DB), skipping"
      else
        for dbfile in "${matched[@]}"; do
          if [ ! -r "$dbfile" ]; then
            ls -la "$dbfile" || true
            dump_diagnostics "${container}.service"
            fail "${container}: sqlite backup file '${dbfile}' is not readable by host user $(id -un) (check UID/GID/keep-id permissions)"
          else
            log "${container}: sqlite backup file '${dbfile}' is host-readable"
          fi
        done
      fi
    elif [ "$btype" = "postgres" ]; then
      if ! podman exec "$container" pg_dumpall -U "$target" --globals-only >/dev/null 2>&1; then
        dump_diagnostics "${container}.service"
        fail "${container}: postgres backup check failed (pg_dumpall -U ${target} --globals-only)"
      else
        log "${container}: postgres backup dump verified for user '${target}'"
      fi
    fi
  done
  shopt -u nullglob
fi

# 8. Host file ownership audit (catches silent subuid drift on non-:U volumes)
if [ "$CHECK_OWNERSHIP" = "true" ]; then
  OWNERSHIP_EXCLUDES=()
  if [ -f "$OWNERSHIP_EXCLUDE_FILE" ]; then
    mapfile -t OWNERSHIP_EXCLUDES < <(grep -v '^[[:space:]]*$' "$OWNERSHIP_EXCLUDE_FILE" || true)
  fi

  for audit_dir in "$STACKS_DATA_DIR" "$STACKS_CONFIG_DIR"; do
    [ -d "$audit_dir" ] || continue

    find_args=("$audit_dir")
    if [ "${#OWNERSHIP_EXCLUDES[@]}" -gt 0 ]; then
      find_args+=("(")
      first_ex=true
      for ex in "${OWNERSHIP_EXCLUDES[@]}"; do
        if [ "$first_ex" = true ]; then
          first_ex=false
        else
          find_args+=(-o)
        fi
        find_args+=(-path "$ex")
      done
      find_args+=(")" -prune -o)
    fi
    find_args+=("!" "(" -uid "$EXPECTED_UID" -a -gid "$EXPECTED_GID" ")" -printf '%M (%m) %U:%G %p\n')

    violations="$(find "${find_args[@]}" 2>/dev/null || true)"
    if [ -n "$violations" ]; then
      v_count="$(printf '%s\n' "$violations" | wc -l)"
      log "=== ownership violations under ${audit_dir} (expected ${EXPECTED_UID}:${EXPECTED_GID}) ==="
      printf '%s\n' "$violations" | head -n 20
      fail "ownership audit: found ${v_count} path(s) under ${audit_dir} not owned by ${EXPECTED_UID}:${EXPECTED_GID}"
    else
      log "ownership audit: all non-:U paths under ${audit_dir} are owned by ${EXPECTED_UID}:${EXPECTED_GID}"
    fi
  done
fi

if [ "${#EXPECTED_FAILURES[@]}" -gt 0 ]; then
  log "=== SELF-TEST: VERIFYING ${#EXPECTED_FAILURES[@]} EXPECTED FAILURE(S) ==="
  MISSED=()
  for expected in "${EXPECTED_FAILURES[@]}"; do
    matched_expected=false
    for actual in "${FAILURES[@]}"; do
      if printf '%s' "$actual" | grep -qF "$expected"; then
        matched_expected=true
        break
      fi
    done
    if [ "$matched_expected" = "true" ]; then
      log "  [CAUGHT] ${expected}"
    else
      log "  [MISSED] ${expected}"
      MISSED+=("$expected")
    fi
  done

  if [ "${#MISSED[@]}" -gt 0 ]; then
    log "FAIL: self-test missed ${#MISSED[@]} expected failure(s) — VM harness checks may be broken!"
    exit 1
  fi

  log "SUCCESS (self-test): all ${#EXPECTED_FAILURES[@]} expected failure(s) were caught"
  exit 0
fi

if [ "${#FAILURES[@]}" -gt 0 ]; then
  log "=== FAILURE SUMMARY (${#FAILURES[@]} failure(s)) ==="
  for f in "${FAILURES[@]}"; do
    log "  - ${f}"
  done
  exit 1
fi

log "SUCCESS: ${#SOCKETS[@]} socket(s), ${#UNITS[@]} service(s), ${#PROBES[@]} HTTP probe(s), and ${#BACKUPS[@]} backup check(s) verified"
