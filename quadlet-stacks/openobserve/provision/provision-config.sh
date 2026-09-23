#!/usr/bin/env bash
set -euo pipefail

# OpenObserve Configuration Provisioning Script
# Provisions dashboards, alert templates, and alert destinations into OpenObserve via the API

# Install required dependencies (Alpine doesn't have curl/jq by default)
echo "Installing dependencies..."
apk add -q --no-cache curl jq gettext

# Configuration from environment variables
OPENOBSERVE_URL="${OPENOBSERVE_URL:-http://localhost:5080}"
OPENOBSERVE_ORG="${OPENOBSERVE_ORG:-default}"
OPENOBSERVE_USER="${ZO_ROOT_USER_EMAIL:-}"
OPENOBSERVE_PASSWORD="${ZO_ROOT_USER_PASSWORD:-}"
DASHBOARDS_DIR="${DASHBOARDS_DIR:-/dashboards}"
ALERT_TEMPLATES_DIR="${ALERT_TEMPLATES_DIR:-/alert-templates}"
ALERT_DESTINATIONS_DIR="${ALERT_DESTINATIONS_DIR:-/alert-destinations}"
ALERTS_DIR="${ALERTS_DIR:-/alerts}"
MAX_RETRIES="${MAX_RETRIES:-30}"
RETRY_DELAY="${RETRY_DELAY:-2}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

log_section() {
    echo -e "${BLUE}[====]${NC} $*"
}

# Wait for OpenObserve to be ready
wait_for_openobserve() {
    log_info "Waiting for OpenObserve to be ready at ${OPENOBSERVE_URL}..."

    local retries=0
    while [ $retries -lt $MAX_RETRIES ]; do
        if curl -sf "${OPENOBSERVE_URL}/healthz" > /dev/null 2>&1; then
            log_info "OpenObserve is ready!"
            return 0
        fi

        retries=$((retries + 1))
        log_warn "OpenObserve not ready yet (attempt ${retries}/${MAX_RETRIES}), waiting ${RETRY_DELAY}s..."
        sleep $RETRY_DELAY
    done

    log_error "OpenObserve did not become ready after ${MAX_RETRIES} attempts"
    return 1
}

# =============================================================================
# DASHBOARD HELPERS
# =============================================================================

# Look up the server-assigned dashboardId(s) for existing dashboards matching a title.
# The OpenObserve list response wraps each dashboard under a versioned key (v1..vN),
# so we use recursive descent (`..`) to find the actual dashboard objects regardless
# of which version key they sit under.
# Prints one dashboardId per line. Prints nothing if none found.
find_existing_dashboard_ids() {
    local title="$1"
    local list_response_file="/tmp/dashboards_list.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X GET \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/dashboards" > "$list_response_file" 2>&1

    http_code=$(tail -n1 "$list_response_file")

    if [ "$http_code" != "200" ]; then
        log_warn "Failed to list dashboards (HTTP ${http_code}), will attempt a fresh create" >&2
        rm -f "$list_response_file"
        return 0
    fi

    local list_body
    list_body=$(head -n -1 "$list_response_file")
    rm -f "$list_response_file"

    # Recursively descend through all nested objects; find any that have a matching
    # .title AND a .dashboardId field. This handles any vN versioned wrapper key.
    # `// empty` ensures null dashboardId values emit nothing.
    echo "$list_body" | jq -r --arg title "$title" \
        '[.. | objects | select(has("dashboardId") and .title == $title) | .dashboardId] | .[] // empty' \
        2>/dev/null
}

# Import a single dashboard — updates in-place if it already exists,
# and removes any duplicate copies with the same title.
import_dashboard() {
    local dashboard_file="$1"
    local dashboard_name
    dashboard_name=$(basename "$dashboard_file" .json)

    log_info "Importing dashboard: ${dashboard_name}"

    # Clean/Validate JSON using jq
    local clean_file="/tmp/${dashboard_name}.json"
    if ! jq . "$dashboard_file" > "$clean_file"; then
        log_error "Invalid JSON in $dashboard_file"
        return 1
    fi

    # Extract the title from the dashboard JSON (used to match against existing dashboards)
    local dashboard_title
    dashboard_title=$(jq -r '.title // empty' "$clean_file" 2>/dev/null || true)
    if [ -z "$dashboard_title" ]; then
        log_warn "Dashboard JSON has no 'title' field, falling back to filename: ${dashboard_name}"
        dashboard_title="$dashboard_name"
    fi

    local api_base="${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/dashboards"
    local response_file="/tmp/${dashboard_name}.response"
    local http_code

    # Find all existing dashboards with this title
    log_info "Checking for existing dashboard with title: ${dashboard_title}"
    local existing_ids
    existing_ids=$(find_existing_dashboard_ids "$dashboard_title")

    local update_id=""
    local duplicate_count=0

    if [ -n "$existing_ids" ]; then
        # Pick the first ID to update; delete any extras (duplicates)
        update_id=$(echo "$existing_ids" | head -n1)
        duplicate_count=$(echo "$existing_ids" | wc -l)

        if [ "$duplicate_count" -gt 1 ]; then
            log_warn "Found ${duplicate_count} copies of '${dashboard_title}', removing duplicates..."
            # Delete all but the first; discard all output (body + status code)
            echo "$existing_ids" | tail -n +2 | while IFS= read -r dup_id; do
                log_info "Deleting duplicate dashboard (id: ${dup_id})..."
                curl -s -o /dev/null -w "" \
                    -X DELETE \
                    -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
                    "${api_base}/${dup_id}"
            done
        fi
    fi

    if [ -n "$update_id" ]; then
        # Dashboard exists — update it via PUT using the server-assigned dashboardId.
        # OpenObserve requires a ?hash= query param for optimistic concurrency control.
        # Fetch the current hash via GET first.
        log_info "Found existing dashboard (id: ${update_id}), fetching hash for update..."
        local hash_response_file="/tmp/${dashboard_name}.hash.response"
        curl -s -w "\n%{http_code}" \
            -X GET \
            -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
            "${api_base}/${update_id}" > "$hash_response_file" 2>&1

        local hash_http_code
        hash_http_code=$(tail -n1 "$hash_response_file")
        local dashboard_hash
        dashboard_hash=$(head -n -1 "$hash_response_file" | jq -r '.hash // empty' 2>/dev/null)
        rm -f "$hash_response_file"

        if [ "$hash_http_code" != "200" ] || [ -z "$dashboard_hash" ]; then
            log_warn "Could not retrieve hash for dashboard (HTTP ${hash_http_code}), hash='${dashboard_hash}')"
            log_warn "Skipping update — you may need to manually delete it and re-run provisioning"
            rm -f "$clean_file"
            return 1
        fi

        log_info "Updating dashboard (id: ${update_id}, hash: ${dashboard_hash})..."
        curl -s -w "\n%{http_code}" \
            -X PUT \
            -H "Content-Type: application/json" \
            -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
            --data-binary @"$clean_file" \
            "${api_base}/${update_id}?hash=${dashboard_hash}" > "$response_file" 2>&1

        http_code=$(tail -n1 "$response_file")

        if [ "$http_code" = "200" ] || [ "$http_code" = "204" ]; then
            log_info "✓ Successfully updated dashboard: ${dashboard_name}"
            rm -f "$response_file" "$clean_file"
            return 0
        else
            log_error "✗ Failed to update dashboard: ${dashboard_name} (HTTP ${http_code})"
            cat "$response_file"
            rm -f "$response_file" "$clean_file"
            return 1
        fi
    fi

    # Dashboard does not exist — create it via POST
    log_info "No existing dashboard found, creating: ${dashboard_name}"

    curl -s -w "\n%{http_code}" \
        -X POST \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        --data-binary @"$clean_file" \
        "$api_base" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    case $http_code in
        200|201)
            log_info "✓ Successfully created dashboard: ${dashboard_name}"
            rm -f "$response_file" "$clean_file"
            return 0
            ;;
        *)
            log_error "✗ Failed to create dashboard: ${dashboard_name} (HTTP ${http_code})"
            cat "$response_file"
            rm -f "$response_file" "$clean_file"
            return 1
            ;;
    esac
}

# =============================================================================
# ALERT TEMPLATE HELPERS
# =============================================================================

# Returns 0 (exists) or 1 (not found) and prints the existing template name if found.
find_existing_alert_template() {
    local template_name="$1"
    local response_file="/tmp/alert_templates_list.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X GET \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/templates" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    if [ "$http_code" != "200" ]; then
        log_warn "Failed to list alert templates (HTTP ${http_code})" >&2
        rm -f "$response_file"
        return 1
    fi

    local list_body
    list_body=$(head -n -1 "$response_file")
    rm -f "$response_file"

    # Check if a template with this name already exists.
    # API may return {"list":[...]} or a top-level array [...]
    local found
    found=$(echo "$list_body" | jq -r --arg name "$template_name" '
        if type == "array" then .
        elif has("list") then .list // []
        else []
        end | map(select(.name == $name)) | .[0].name // empty
    ' 2>/dev/null)

    if [ -n "$found" ]; then
        return 0
    fi
    return 1
}

# Import a single alert template — skips if one with the same name already exists.
import_alert_template() {
    local template_file="$1"
    local template_name
    template_name=$(basename "$template_file" .json)

    log_info "Processing alert template: ${template_name}"

    # Validate JSON
    local clean_file="/tmp/tmpl_${template_name}.json"
    if ! jq . "$template_file" > "$clean_file"; then
        log_error "Invalid JSON in $template_file"
        return 1
    fi

    # Use the 'name' field from the JSON if present, otherwise use filename
    local name_in_file
    name_in_file=$(jq -r '.name // empty' "$clean_file" 2>/dev/null || true)
    local lookup_name="${name_in_file:-$template_name}"

    log_info "Checking for existing alert template: ${lookup_name}"
    if find_existing_alert_template "$lookup_name"; then
        # Template exists — update via PUT
        log_info "Template '${lookup_name}' exists, updating via PUT..."
        local response_file="/tmp/tmpl_${template_name}.response"
        local http_code

        curl -s -w "\n%{http_code}" \
            -X PUT \
            -H "Content-Type: application/json" \
            -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
            --data-binary @"$clean_file" \
            "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/templates/${lookup_name}" > "$response_file" 2>&1

        http_code=$(tail -n1 "$response_file")

        case $http_code in
            200|201|204)
                log_info "✓ Successfully updated alert template: ${lookup_name}"
                rm -f "$response_file" "$clean_file"
                return 0
                ;;
            *)
                log_error "✗ Failed to update alert template: ${lookup_name} (HTTP ${http_code})"
                head -n -1 "$response_file" | head -c 500
                rm -f "$response_file" "$clean_file"
                return 1
                ;;
        esac
    fi

    log_info "Creating alert template: ${lookup_name}"
    local response_file="/tmp/tmpl_${template_name}.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X POST \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        --data-binary @"$clean_file" \
        "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/templates" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    case $http_code in
        200|201)
            log_info "✓ Successfully created alert template: ${lookup_name}"
            rm -f "$response_file" "$clean_file"
            return 0
            ;;
        *)
            log_error "✗ Failed to create alert template: ${lookup_name} (HTTP ${http_code})"
            head -n -1 "$response_file" | head -c 500
            rm -f "$response_file" "$clean_file"
            return 1
            ;;
    esac
}

# =============================================================================
# ALERT DESTINATION HELPERS
# =============================================================================

# Returns 0 (exists) or 1 (not found).
find_existing_alert_destination() {
    local dest_name="$1"
    local response_file="/tmp/alert_destinations_list.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X GET \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/destinations" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    if [ "$http_code" != "200" ]; then
        log_warn "Failed to list alert destinations (HTTP ${http_code})" >&2
        rm -f "$response_file"
        return 1
    fi

    local list_body
    list_body=$(head -n -1 "$response_file")
    rm -f "$response_file"

    local found
    found=$(echo "$list_body" | jq -r --arg name "$dest_name" '
        if type == "array" then .
        elif has("list") then .list // []
        else []
        end | map(select(.name == $name)) | .[0].name // empty
    ' 2>/dev/null)

    if [ -n "$found" ]; then
        return 0
    fi
    return 1
}

# Import a single alert destination — skips if one with the same name already exists.
import_alert_destination() {
    local dest_file="$1"
    local dest_filename
    dest_filename=$(basename "$dest_file" .json)

    log_info "Processing alert destination: ${dest_filename}"

    # Validate JSON and substitute valid env vars
    local clean_file="/tmp/dest_${dest_filename}.json"
    if ! envsubst '$NTFY_ADMIN_TOKEN $NTFY_URL' < "$dest_file" | jq . > "$clean_file"; then
        log_error "Invalid JSON in $dest_file"
        return 1
    fi

    # Use the 'name' field from the JSON if present, otherwise use filename
    local name_in_file
    name_in_file=$(jq -r '.name // empty' "$clean_file" 2>/dev/null || true)
    local lookup_name="${name_in_file:-$dest_filename}"

    log_info "Checking for existing alert destination: ${lookup_name}"
    if find_existing_alert_destination "$lookup_name"; then
        # Destination exists — update via PUT
        log_info "Destination '${lookup_name}' exists, updating via PUT..."
        local response_file="/tmp/dest_${dest_filename}.response"
        local http_code

        curl -s -w "\n%{http_code}" \
            -X PUT \
            -H "Content-Type: application/json" \
            -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
            --data-binary @"$clean_file" \
            "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/destinations/${lookup_name}" > "$response_file" 2>&1

        http_code=$(tail -n1 "$response_file")

        case $http_code in
            200|201|204)
                log_info "✓ Successfully updated alert destination: ${lookup_name}"
                rm -f "$response_file" "$clean_file"
                return 0
                ;;
            *)
                log_error "✗ Failed to update alert destination: ${lookup_name} (HTTP ${http_code})"
                head -n -1 "$response_file" | head -c 500
                rm -f "$response_file" "$clean_file"
                return 1
                ;;
        esac
    fi

    log_info "Creating alert destination: ${lookup_name}"
    local response_file="/tmp/dest_${dest_filename}.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X POST \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        --data-binary @"$clean_file" \
        "${OPENOBSERVE_URL}/api/${OPENOBSERVE_ORG}/alerts/destinations" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    case $http_code in
        200|201)
            log_info "✓ Successfully created alert destination: ${lookup_name}"
            rm -f "$response_file" "$clean_file"
            return 0
            ;;
        *)
            log_error "✗ Failed to create alert destination: ${lookup_name} (HTTP ${http_code})"
            head -n -1 "$response_file" | head -c 500
            rm -f "$response_file" "$clean_file"
            return 1
            ;;
    esac
}

# =============================================================================
# MAIN
# =============================================================================

provision_dir() {
    local label="$1"
    local dir="$2"
    local import_fn="$3"

    log_section "${label}"

    if [ ! -d "$dir" ]; then
        log_warn "${label} directory does not exist: ${dir} — skipping"
        return 0
    fi

    local files
    files=$(find "$dir" -maxdepth 1 -name "*.json" -type f 2>/dev/null | sort || true)

    if [ -z "$files" ]; then
        log_warn "No JSON files found in ${dir} — skipping"
        return 0
    fi

    local success_count=0
    local fail_count=0

    while IFS= read -r f; do
        [ -n "$f" ] || continue
        if $import_fn "$f"; then
            success_count=$((success_count + 1))
        else
            fail_count=$((fail_count + 1))
        fi
    done <<EOF
$files
EOF

    log_info "${label}: imported/verified ${success_count}, failed ${fail_count}"
    [ "$fail_count" -eq 0 ]
}

# =============================================================================
# ALERT HELPERS
# =============================================================================

# Prints the alert ID to stdout if found, returns 0; returns 1 if not found.
find_existing_alert() {
    local alert_name="$1"
    local response_file="/tmp/alerts_list.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X GET \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        "${OPENOBSERVE_URL}/api/v2/${OPENOBSERVE_ORG}/alerts" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    if [ "$http_code" != "200" ]; then
        log_warn "Failed to list alerts (HTTP ${http_code})" >&2
        rm -f "$response_file"
        return 1
    fi

    local list_body
    list_body=$(head -n -1 "$response_file")
    rm -f "$response_file"

    local found_id
    found_id=$(echo "$list_body" | jq -r --arg name "$alert_name" '
        if type == "array" then .
        elif has("list") then .list // []
        elif has("alerts") then .alerts // []
        else []
        end | map(select(.name == $name)) | (.[0].alert_id // .[0].id) // empty
    ' 2>/dev/null)

    if [ -n "$found_id" ]; then
        echo "$found_id"
        return 0
    fi
    return 1
}

# Import a single alert — skips if one with the same name already exists on that stream.
import_alert() {
    local alert_file="$1"
    local alert_filename
    alert_filename=$(basename "$alert_file" .json)

    log_info "Processing alert: ${alert_filename}"

    # Validate JSON
    local clean_file="/tmp/alert_${alert_filename}.json"
    if ! jq . "$alert_file" > "$clean_file"; then
        log_error "Invalid JSON in $alert_file"
        return 1
    fi

    local name_in_file stream_type stream_name
    name_in_file=$(jq -r '.name // empty' "$clean_file" 2>/dev/null || true)
    stream_type=$(jq -r '.stream_type // "logs"' "$clean_file" 2>/dev/null || true)
    stream_name=$(jq -r '.stream_name // empty' "$clean_file" 2>/dev/null || true)
    local lookup_name="${name_in_file:-$alert_filename}"

    if [ -z "$stream_name" ]; then
        log_error "Alert JSON '${alert_filename}' is missing stream_name field"
        rm -f "$clean_file"
        return 1
    fi

    log_info "Checking for existing alert '${lookup_name}'"
    local existing_id
    existing_id=$(find_existing_alert "$lookup_name" 2>/dev/null)
    local alert_exists=$?

    if [ $alert_exists -eq 0 ] && [ -n "$existing_id" ]; then
        # Alert exists — update via PUT using its ID
        log_info "Alert '${lookup_name}' exists (id: ${existing_id}), updating via PUT..."
        local response_file="/tmp/alert_${alert_filename}.response"
        local http_code

        curl -s -w "\n%{http_code}" \
            -X PUT \
            -H "Content-Type: application/json" \
            -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
            --data-binary @"$clean_file" \
            "${OPENOBSERVE_URL}/api/v2/${OPENOBSERVE_ORG}/alerts/${existing_id}" > "$response_file" 2>&1

        http_code=$(tail -n1 "$response_file")

        case $http_code in
            200|201|204)
                log_info "✓ Successfully updated alert: ${lookup_name}"
                rm -f "$response_file" "$clean_file"
                return 0
                ;;
            *)
                log_error "✗ Failed to update alert: ${lookup_name} (HTTP ${http_code})"
                head -n -1 "$response_file" | head -c 500
                rm -f "$response_file" "$clean_file"
                return 1
                ;;
        esac
    fi

    log_info "Creating alert: ${lookup_name}"
    local response_file="/tmp/alert_${alert_filename}.response"
    local http_code

    curl -s -w "\n%{http_code}" \
        -X POST \
        -H "Content-Type: application/json" \
        -u "${OPENOBSERVE_USER}:${OPENOBSERVE_PASSWORD}" \
        --data-binary @"$clean_file" \
        "${OPENOBSERVE_URL}/api/v2/${OPENOBSERVE_ORG}/alerts" > "$response_file" 2>&1

    http_code=$(tail -n1 "$response_file")

    case $http_code in
        200|201)
            log_info "✓ Successfully created alert: ${lookup_name}"
            rm -f "$response_file" "$clean_file"
            return 0
            ;;
        *)
            log_error "✗ Failed to create alert: ${lookup_name} (HTTP ${http_code})"
            head -n -1 "$response_file" | head -c 500
            rm -f "$response_file" "$clean_file"
            return 1
            ;;
    esac
}

main() {
    log_info "OpenObserve Configuration Provisioning Script"
    log_info "============================================="
    log_info "OpenObserve URL:  ${OPENOBSERVE_URL}"
    log_info "Organization:     ${OPENOBSERVE_ORG}"

    # Validate required environment variables
    if [ -z "$OPENOBSERVE_USER" ] || [ -z "$OPENOBSERVE_PASSWORD" ]; then
        log_error "ZO_ROOT_USER_EMAIL and ZO_ROOT_USER_PASSWORD must be set"
        exit 1
    fi

    # Wait for OpenObserve to be ready
    if ! wait_for_openobserve; then
        log_error "Failed to connect to OpenObserve"
        exit 1
    fi

    local overall_fail=0

    # 1. Alert templates must exist before destinations (destinations reference templates)
    provision_dir "Alert Templates" "$ALERT_TEMPLATES_DIR" import_alert_template \
        || overall_fail=$((overall_fail + 1))

    # 2. Alert destinations (reference templates by name)
    provision_dir "Alert Destinations" "$ALERT_DESTINATIONS_DIR" import_alert_destination \
        || overall_fail=$((overall_fail + 1))

    # 3. Alerts (reference destinations by name)
    provision_dir "Alerts" "$ALERTS_DIR" import_alert \
        || overall_fail=$((overall_fail + 1))

    # 4. Dashboards
    provision_dir "Dashboards" "$DASHBOARDS_DIR" import_dashboard \
        || overall_fail=$((overall_fail + 1))

    log_info "============================================="
    if [ "$overall_fail" -gt 0 ]; then
        log_error "Provisioning completed with ${overall_fail} section failure(s)"
        exit 1
    fi

    log_info "✓ All provisioning complete!"
    exit 0
}

main "$@"
