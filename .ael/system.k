import ael
import ael.impl
import ael.ref

ael.Requirement("publish_html") {
    title = "Publish HTML pages"
    statement = "Authenticated callers publish HTML and receive a URL that serves the stored Page."
    description = "Publishing validates HTML size and content, applies TTL or permanent expiry, optionally hashes a password, and persists the Page before returning its URL."
}

ael.Requirement("custom_slug") {
    title = "Choose and reclaim slugs"
    statement = "Callers choose validated non-reserved slugs and reclaim expired slugs under ownership and grace rules."
    description = "A custom slug conflicts while a Page is active or permanent; an expired slug stays reserved to its owner or an admin during the grace period and returns to the namespace afterwards."
}

ael.Requirement("update_page") {
    title = "Update pages in place"
    statement = "Owners and admins replace a Page HTML in place while keeping its slug, URL, and identity."
    description = "Update keeps owner, password, creation time, and file name; omitted TTL and title keep their current values."
}

ael.Requirement("expire_delete") {
    title = "Expire and delete pages"
    statement = "Owners and admins expire or delete Pages, and expired Pages return 410 then 404."
    description = "Expiry is immediate; the Page returns 410 Gone during the grace period and 404 Not Found afterwards while periodic cleanup removes its row and file."
}

ael.Requirement("password_protect") {
    title = "Protect pages with passwords"
    statement = "Callers protect a Page with a password and visitors unlock it through a signed session cookie."
    description = "Visitors submit the password through an HTML form, receive an HMAC-signed cookie bound to the slug and expiry, and then read the HTML."
}

ael.Requirement("manage_keys") {
    title = "Manage publisher keys"
    statement = "Admins create, list, and revoke publisher API keys while revoked keys fail authentication."
    description = "Publisher keys are returned once at creation, stored as hashes, and bind Pages to an owner identity."
}

ael.Requirement("cli_and_server") {
    title = "Run CLI and server"
    statement = "The CLI publishes and manages Pages against a server that starts from a generated configuration."
    description = "The same binary provides client commands, first-run config generation with secrets, and the HTTP server with cleanup and graceful shutdown."
}

ael.Requirement("rate_limits") {
    title = "Limit abusive request rates"
    statement = "The server limits publish and update requests per key and password attempts per client address."
    description = "Rejected requests report Retry-After and do not reach persistence or password verification."
}

ael.Measure("upload_bytes") {
    title = "Uploaded HTML bytes"
    statement = "The size in bytes of one published or updated HTML document compared with the upload limit."
    scope = [ref.component("publish"), ref.component("server")]
    unit = "bytes"
}

ael.Measure("publish_requests") {
    title = "Publish requests per hour"
    statement = "The count of publish and update requests accepted per identity within one hour."
    scope = [ref.component("server")]
    unit = "requests/hour"
}

ael.Constraint("slug_shape") {
    title = "Slug character shape"
    statement = "A slug is 3-64 characters with alphanumeric ends and alphanumeric, hyphen, underscore inside."
    description = "Slugs preserve letter case and cannot contain path separators, dots, or spaces."
    category = "compatibility"
    scope = [ref.component("auth"), ref.component("publish"), ref.component("cli")]
}

ael.Constraint("reserved_slugs") {
    title = "Reserved slug names"
    statement = "The slugs health, api, and admin remain reserved case-insensitively and cannot be published."
    category = "policy"
    scope = [ref.component("auth"), ref.component("publish"), ref.component("cli")]
}

ael.Constraint("upload_size_limit") {
    title = "Upload size limit"
    statement = "Published HTML must not exceed max_upload_bytes, defaulting to ten megabytes."
    category = "resource"
    scope = [ref.component("publish"), ref.component("server")]
    bounds = [ael.Bound {
        measure = ref.measure("upload_bytes")
        op = "<="
        limit = 10485760
        workload = "default configuration"
    }]
}

ael.Constraint("password_format") {
    title = "Argon2id password storage"
    statement = "Passwords hash with argon2id and are capped at 1024 characters before storage."
    category = "security"
    scope = [ref.component("auth"), ref.component("publish")]
}

ael.Constraint("session_cookie_ttl") {
    title = "Session cookie lifetime"
    statement = "A password unlock cookie expires within one hour and never outlives its Page."
    category = "security"
    scope = [ref.component("auth"), ref.component("server")]
}

ael.Constraint("rate_quota") {
    title = "Request rate quotas"
    statement = "Default limits allow sixty publishes per key-hour and ten password attempts per minute."
    category = "resource"
    scope = [ref.component("server")]
    bounds = [ael.Bound {
        measure = ref.measure("publish_requests")
        op = "<="
        limit = 60
        workload = "default configuration per key or admin identity"
    }]
}

ael.Constraint("config_secrets") {
    title = "Configuration secrets and URL"
    statement = "Server configuration requires a fly_ admin key, a 32-character session secret, and an absolute base URL."
    category = "security"
    scope = [ref.component("config")]
}

ael.Constraint("config_file_permissions") {
    title = "Private configuration file"
    statement = "WriteNew creates config.toml with mode 0600 and refuses to overwrite an existing file."
    category = "security"
    scope = [ref.component("config")]
}

ael.Invariant("active_slug_unique") {
    title = "Active slugs stay unique"
    statement = "An active or permanent slug conflicts and is never overwritten or reclaimed."
    description = "Slug identity is enforced by the file link or rename and by the SQLite primary key inside one transaction."
    category = "consistency"
    scope = [ref.component("store"), ref.component("publish"), ref.component("store").state("page_catalog")]
}

ael.Invariant("reclaim_policy") {
    title = "Grace reclaim ownership"
    statement = "Expired slugs inside grace are reclaimable only by owner or admin, afterwards by any authenticated key."
    description = "A reclaim resets title, password, owner, creation time, and TTL instead of inheriting old Page metadata."
    category = "security"
    scope = [ref.component("store"), ref.component("publish"), ref.component("store").state("page_catalog")]
}

ael.Invariant("update_identity") {
    title = "Update preserves Page identity"
    statement = "Update preserves slug, file name, owner, password hash, creation time, and unspecified expiry."
    category = "consistency"
    scope = [ref.component("store"), ref.component("publish"), ref.component("store").state("page_catalog")]
}

ael.Invariant("expiry_masking") {
    title = "Expired page responses"
    statement = "Expired Pages answer 410 inside the grace period and 404 after it elapses."
    description = "The store rejects updates of expired rows before touching their HTML file, and cleanup removes rows only after grace."
    category = "consistency"
    scope = [ref.component("server"), ref.component("store"), ref.component("store").state("page_catalog")]
}

ael.Invariant("ownership_masking") {
    title = "Foreign pages stay hidden"
    statement = "Publishers never see or mutate foreign Pages, which surface as not found."
    description = "Malformed, missing, and foreign slugs all map to the same not-found error so ownership cannot be probed."
    category = "security"
    scope = [ref.component("pages"), ref.component("server"), ref.component("store")]
}

ael.Invariant("atomic_page_write") {
    title = "Atomic page file writes"
    statement = "Page files are written and synced before atomic placement, and failed updates keep prior content."
    description = "Temporary upload files live inside the pages directory, are synced and closed, then linked or renamed into place."
    category = "consistency"
    scope = [ref.component("store"), ref.component("store").state("page_catalog")]
}

ael.Invariant("credential_integrity") {
    title = "Credential verification and storage"
    statement = "API keys are stored only as SHA-256 hashes and revoked keys cannot authenticate."
    description = "Admin key comparison uses constant-time comparison and password verification uses constant-time comparison over argon2id output."
    category = "security"
    scope = [ref.component("auth"), ref.component("server"), ref.component("store"), ref.component("store").state("api_keys")]
}

ael.Invariant("cookie_binding") {
    title = "Session cookies bind slug and expiry"
    statement = "A session cookie is bound to its slug and expiry and ignores tampered values."
    category = "security"
    scope = [ref.component("auth"), ref.component("server")]
}

ael.Invariant("list_scoping") {
    title = "Listing follows ownership"
    statement = "Publishers list only their own Pages while admins list every Page."
    category = "security"
    scope = [ref.component("pages"), ref.component("store")]
}

ael.Invariant("no_store_headers") {
    title = "Served pages stay uncached"
    statement = "Served Pages carry noindex and no-store headers and never answer conditional requests with 304."
    description = "ServeContent receives a zero modification time so an update cannot be masked by a stale If-Modified-Since header."
    category = "consistency"
    scope = [ref.component("server")]
}

ael.Interface("wire_api") {
    title = "HTTP JSON API"
    statement = "The HTTP wire contract exchanges JSON requests and responses between CLI client and server."
    mechanism = "wire"
    compatibility = "JSON field names defined in internal/api with no version negotiation."
    delivery = "Synchronous request and response over HTTP with bearer authentication."
    preserves = [ref.invariant("ownership_masking")]
}

ael.State(ref.component("store"), "page_catalog") {
    title = "Page catalog and files"
    statement = "SQLite page rows and files persist Page metadata, ownership, and HTML across restarts."
    form = "store"
    persistence = "disk"
    access = "owner_only"
    concurrency = "single_owner"
    consistency = "Each Page row matches one HTML file; replacements become visible after synced temporary files are moved into place."
    preserves = [
        ref.invariant("active_slug_unique"),
        ref.invariant("reclaim_policy"),
        ref.invariant("update_identity"),
        ref.invariant("expiry_masking"),
        ref.invariant("atomic_page_write"),
    ]
}

ael.State(ref.component("store"), "api_keys") {
    title = "API key table"
    statement = "The api_keys table stores key names, roles, SHA-256 hashes, and revocation times."
    form = "store"
    persistence = "disk"
    access = "owner_only"
    concurrency = "single_owner"
    preserves = [ref.invariant("credential_integrity")]
}

ael.State(ref.component("config"), "server_config") {
    title = "Server configuration file"
    statement = "config.toml holds listen address, base URL, admin key, cookie secret, and Page limits."
    form = "store"
    persistence = "disk"
    access = "owner_only"
}

ael.State(ref.component("server"), "rate_windows") {
    title = "In-memory rate windows"
    statement = "Per-identity request timestamps enforce upload and password attempt windows in memory."
    form = "cache"
    persistence = "memory"
    access = "owner_only"
    concurrency = "mutex"
    invalidation = "Entries older than the limiter window are dropped on each allow check."
}

ael.State(ref.component("cli"), "client_config") {
    title = "Client configuration file"
    statement = "The client config file stores server URL and API keys with private permissions."
    form = "store"
    persistence = "disk"
    access = "owner_only"
    consistency = "Writes go to a synced temporary file and are renamed into place with mode 0600."
}

ael.Component("api") {
    title = "Wire API types"
    statement = "Wire types define JSON request and response shapes shared by server and client."
    runtime = "in_process_go_package"
    forbids = [
        ael.Forbid(ref.component("auth")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("cli")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("cli_entry")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("client")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("config")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("pages")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("publish")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("server")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
        ael.Forbid(ref.component("store")) {reason = "Wire types stay free of runtime dependencies shared by both client and server."}
    ]
}

ael.Component("auth") {
    title = "Credentials and slug primitives"
    statement = "Auth provides password hashing, API key derivation, signed cookies, and slug validation rules."
    runtime = "in_process_go_package"
    preserves = [ref.invariant("credential_integrity"), ref.invariant("cookie_binding")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
        ael.Forbid(ref.component("client")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
        ael.Forbid(ref.component("pages")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
        ael.Forbid(ref.component("publish")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
        ael.Forbid(ref.component("server")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
        ael.Forbid(ref.component("store")) {reason = "Auth primitives stay independent of transports, storage, and server state."}
    ]
}

ael.Component("config") {
    title = "Server configuration"
    statement = "Config loads TOML settings, applies defaults, validates secrets, and generates first-run configuration."
    runtime = "in_process_go_package"
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "Configuration loading stays independent of runtime services and transports."}
        ael.Forbid(ref.component("client")) {reason = "Configuration loading stays independent of runtime services and transports."}
        ael.Forbid(ref.component("pages")) {reason = "Configuration loading stays independent of runtime services and transports."}
        ael.Forbid(ref.component("publish")) {reason = "Configuration loading stays independent of runtime services and transports."}
        ael.Forbid(ref.component("server")) {reason = "Configuration loading stays independent of runtime services and transports."}
        ael.Forbid(ref.component("store")) {reason = "Configuration loading stays independent of runtime services and transports."}
    ]
}

ael.Component("store") {
    title = "SQLite and file store"
    statement = "Store persists Pages, HTML files, and API keys in SQLite and the pages directory."
    runtime = "in_process_go_package"
    preserves = [
        ref.invariant("active_slug_unique"),
        ref.invariant("reclaim_policy"),
        ref.invariant("update_identity"),
        ref.invariant("expiry_masking"),
        ref.invariant("atomic_page_write"),
        ref.invariant("credential_integrity"),
    ]
    satisfies = [ref.requirement("custom_slug"), ref.requirement("expire_delete")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "Persistence stays independent of domain rules and transports so callers depend downward."}
        ael.Forbid(ref.component("client")) {reason = "Persistence stays independent of domain rules and transports so callers depend downward."}
        ael.Forbid(ref.component("pages")) {reason = "Persistence stays independent of domain rules and transports so callers depend downward."}
        ael.Forbid(ref.component("publish")) {reason = "Persistence stays independent of domain rules and transports so callers depend downward."}
        ael.Forbid(ref.component("server")) {reason = "Persistence stays independent of domain rules and transports so callers depend downward."}
    ]
}

ael.Component("publish") {
    title = "Publish rules"
    statement = "Publish validates content, TTL, passwords, and slugs before persisting Pages through a seam."
    runtime = "in_process_go_package"
    uses = [
        ael.Use(ref.component("auth")) {purpose = "Validates slugs and hashes or generates credentials."}
        ael.Use(ref.component("store")) {purpose = "Creates, reclaims, and updates persisted Pages."}
    ]
    preserves = [
        ref.invariant("active_slug_unique"),
        ref.invariant("reclaim_policy"),
        ref.invariant("update_identity"),
    ]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug"), ref.requirement("update_page")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "Publish rules sit behind the persistence seam and must not import transports."}
        ael.Forbid(ref.component("client")) {reason = "Publish rules sit behind the persistence seam and must not import transports."}
        ael.Forbid(ref.component("server")) {reason = "Publish rules sit behind the persistence seam and must not import transports."}
    ]
}

ael.Component("pages") {
    title = "Page management rules"
    statement = "Pages applies listing, ownership, expiry, deletion, and presentation rules behind a store seam."
    runtime = "in_process_go_package"
    uses = [
        ael.Use(ref.component("api")) {purpose = "Presents Pages as API wire records."}
        ael.Use(ref.component("auth")) {purpose = "Validates slugs before ownership checks."}
        ael.Use(ref.component("store")) {purpose = "Reads, lists, expires, and deletes Pages."}
    ]
    preserves = [ref.invariant("ownership_masking"), ref.invariant("list_scoping")]
    satisfies = [ref.requirement("expire_delete")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "Page management rules sit behind the store seam and must not import transports."}
        ael.Forbid(ref.component("client")) {reason = "Page management rules sit behind the store seam and must not import transports."}
        ael.Forbid(ref.component("server")) {reason = "Page management rules sit behind the store seam and must not import transports."}
    ]
}

ael.Component("server") {
    title = "HTTP server adapter"
    statement = "Server exposes HTTP endpoints, authenticates callers, serves Pages, and maps domain errors to statuses."
    runtime = "in_process_go_package"
    uses = [
        ael.Use(ref.component("api")) {purpose = "Encodes and decodes JSON wire types."}
        ael.Use(ref.component("auth")) {purpose = "Authenticates keys, verifies passwords, and signs cookies."}
        ael.Use(ref.component("config")) {purpose = "Reads validated server configuration values."}
        ael.Use(ref.component("pages")) {purpose = "Applies Page management rules."}
        ael.Use(ref.component("publish")) {purpose = "Applies Page publish and update rules."}
        ael.Use(ref.component("store")) {purpose = "Persists state and reads persisted Pages."}
    ]
    implements = [ref.interface("wire_api")]
    preserves = [
        ref.invariant("expiry_masking"),
        ref.invariant("ownership_masking"),
        ref.invariant("credential_integrity"),
        ref.invariant("cookie_binding"),
        ref.invariant("no_store_headers"),
    ]
    satisfies = [ref.requirement("publish_html"), ref.requirement("update_page"), ref.requirement("password_protect"), ref.requirement("manage_keys"), ref.requirement("rate_limits")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "The HTTP server must not depend on the CLI command layer."}
        ael.Forbid(ref.component("client")) {reason = "The HTTP server must not depend on its own HTTP client."}
    ]
}

ael.Component("client") {
    title = "HTTP API client"
    statement = "Client sends authenticated HTTP requests to the server and maps responses to wire types or errors."
    runtime = "in_process_go_package"
    uses = [
        ael.Use(ref.component("api")) {purpose = "Serializes requests and decodes responses as wire types."}
    ]
    consumes = [ref.interface("wire_api")]
    satisfies = [ref.requirement("publish_html"), ref.requirement("update_page"), ref.requirement("expire_delete"), ref.requirement("manage_keys")]
    forbids = [
        ael.Forbid(ref.component("cli")) {reason = "The HTTP client depends only on wire types and cannot import server or CLI code."}
        ael.Forbid(ref.component("pages")) {reason = "The HTTP client depends only on wire types and cannot import server or CLI code."}
        ael.Forbid(ref.component("publish")) {reason = "The HTTP client depends only on wire types and cannot import server or CLI code."}
        ael.Forbid(ref.component("server")) {reason = "The HTTP client depends only on wire types and cannot import server or CLI code."}
        ael.Forbid(ref.component("store")) {reason = "The HTTP client depends only on wire types and cannot import server or CLI code."}
    ]
}

ael.Component("cli") {
    title = "Command line interface"
    statement = "CLI parses commands and flags, reads input, calls the client or server, and formats output."
    runtime = "subprocess_cli"
    uses = [
        ael.Use(ref.component("api")) {purpose = "Builds request payloads and decodes JSON output."}
        ael.Use(ref.component("auth")) {purpose = "Validates local slugs and parses page references."}
        ael.Use(ref.component("client")) {purpose = "Calls remote server endpoints for client commands."}
        ael.Use(ref.component("config")) {purpose = "Generates and loads server configuration for local commands."}
        ael.Use(ref.component("publish")) {purpose = "Reuses publish validation error messages for local checks."}
        ael.Use(ref.component("server")) {purpose = "Runs the HTTP server for the serve command."}
        ael.Use(ref.component("store")) {purpose = "Opens the store for the serve command."}
    ]
    preserves = [ref.invariant("list_scoping")]
    satisfies = [ref.requirement("cli_and_server")]
}

ael.Component("cli_entry") {
    title = "CLI process entry"
    statement = "The process entry point runs the CLI command dispatcher and converts errors into exit status."
    runtime = "subprocess_cli"
    uses = [
        ael.Use(ref.component("cli")) {purpose = "Executes all flyer subcommands."}
    ]
}

ael.Component("e2e") {
    title = "End-to-end test suite"
    statement = "End-to-end tests build the real binary and exercise server and CLI boundaries over loopback."
    runtime = "go_test_suite"
    uses = [
        ael.Use(ref.component("api")) {purpose = "Builds JSON requests and decodes API responses."}
    ]
}

ael.Component("npm_launcher") {
    title = "npm launcher package"
    statement = "The npm package installs the correct flyer binary and forwards arguments to it."
    runtime = "node_package"
}

ael.Operation(ref.component("auth"), "validate_slug") {
    title = "Validate slug rules"
    statement = "Validation accepts slug shapes and rejects reserved names before publishing or update references."
    errors = {
        invalid_shape = "The CLI, publish, and pages reject the slug before persistence or lookup."
        reserved_name = "Publishing rejects the slug because it collides with a server route."
    }
}

ael.Operation(ref.component("auth"), "hash_password") {
    title = "Hash and verify passwords"
    statement = "Password hashing derives argon2id encodings and verification compares correctly without leaking the password."
    preserves = [ref.invariant("credential_integrity")]
    errors = {
        too_long = "Publishing rejects passwords longer than 1024 characters."
        malformed_hash = "Verification reports the stored hash as unusable."
        mismatch = "Verification returns false so the visitor sees the password prompt again."
    }
}

ael.Operation(ref.component("auth"), "generate_credentials") {
    title = "Generate slugs and keys"
    statement = "Generation produces eight-character Base62 slugs and fly_ API keys whose SHA-256 hash is stored."
    errors = {
        random_failure = "Publishing reports a slug generation failure and key creation reports a server error."
    }
}

ael.Operation(ref.component("auth"), "sign_session") {
    title = "Sign password sessions"
    statement = "Signed session values bind a slug and expiry, and cookie expiry never exceeds the Page expiry."
    preserves = [ref.invariant("cookie_binding")]
    errors = {
        invalid_signature = "The server treats the cookie as absent and renders the password prompt."
        expired = "The server renders the password prompt because the signed expiry has passed."
    }
}

ael.Operation(ref.component("config"), "load_config") {
    title = "Load server configuration"
    statement = "Loading reads TOML, fills defaults, trims the base URL, and validates required secrets and limits."
    reads = [ref.component("config").state("server_config")]
    errors = {
        missing_or_malformed = "The server refuses to start and reports the configuration path."
        invalid_value = "The server refuses to start before binding a listener."
    }
}

ael.Operation(ref.component("config"), "write_new_config") {
    title = "Write first-run configuration"
    statement = "First-run initialization writes a private configuration with fresh secrets and never overwrites an existing file."
    writes = [ref.component("config").state("server_config")]
    satisfies = [ref.requirement("cli_and_server")]
    errors = {
        already_exists = "Initialization fails without touching the existing config.toml."
        write_failed = "Initialization reports the filesystem error and leaves no partial file."
    }
}

ael.Operation(ref.component("store"), "open_store") {
    title = "Open persistence store"
    statement = "Opening creates the pages directory, database schema, and a single WAL connection with foreign keys."
    errors = {
        open_failed = "The server refuses to start when the directory or SQLite cannot be opened."
    }
}

ael.Operation(ref.component("store"), "create_page") {
    title = "Create page row and file"
    statement = "Creating a Page links synced HTML and inserts one row, rejecting duplicate slugs without overwriting."
    writes = [ref.component("store").state("page_catalog")]
    preserves = [ref.invariant("active_slug_unique"), ref.invariant("atomic_page_write")]
    errors = {
        slug_exists = "The caller rejects the collision and the existing file and row stay unchanged."
        store_error = "Publishing reports that the Page could not be stored."
    }
}

ael.Operation(ref.component("store"), "create_or_reclaim_page") {
    title = "Create or reclaim custom slug"
    statement = "Custom-slug publishing creates a new Page or reclaims an expired slug according to grace ownership."
    writes = [ref.component("store").state("page_catalog")]
    preserves = [ref.invariant("active_slug_unique"), ref.invariant("reclaim_policy"), ref.invariant("atomic_page_write")]
    errors = {
        slug_exists = "Active slugs and grace-protected slugs conflict with HTTP 409."
        reclaim_denied = "A non-owner key inside grace receives the same conflict as an active slug."
    }
}

ael.Operation(ref.component("store"), "update_page") {
    title = "Update stored page"
    statement = "Updating writes synced HTML and updates metadata only while the Page remains unexpired."
    writes = [ref.component("store").state("page_catalog")]
    preserves = [ref.invariant("update_identity"), ref.invariant("atomic_page_write")]
    errors = {
        not_found = "The HTTP layer reports the Page as not found."
        expired = "The update is rejected with HTTP 409 and the old row and file stay unchanged."
    }
}

ael.Operation(ref.component("store"), "read_page") {
    title = "Read page metadata and file"
    statement = "Reading returns Page metadata and opens only validated page file names inside the pages directory."
    reads = [ref.component("store").state("page_catalog")]
    errors = {
        not_found = "The server renders 404 or the management layer masks missing rows."
        invalid_file_name = "Opening refuses names containing path traversal or empty values."
    }
}

ael.Operation(ref.component("store"), "list_pages") {
    title = "List stored pages"
    statement = "Listing filters by owner when given and orders Pages newest first with stable tie-breaking."
    reads = [ref.component("store").state("page_catalog")]
    preserves = [ref.invariant("list_scoping")]
    errors = {
        query_failed = "The management layer reports that pages could not be listed."
    }
}

ael.Operation(ref.component("store"), "expire_page") {
    title = "Expire stored page"
    statement = "Expiring sets the Page expiry to now and rejects already expired or missing slugs."
    writes = [ref.component("store").state("page_catalog")]
    errors = {
        not_found = "The management layer reports page not found."
        expired = "The HTTP layer reports HTTP 409 page already expired."
    }
}

ael.Operation(ref.component("store"), "delete_page") {
    title = "Delete stored page"
    statement = "Deleting removes the Page row and then its HTML file, reporting missing slugs."
    writes = [ref.component("store").state("page_catalog")]
    errors = {
        not_found = "The management layer reports page not found."
        delete_failed = "The management layer reports that the Page could not be deleted."
    }
}

ael.Operation(ref.component("store"), "cleanup_pages") {
    title = "Clean expired pages"
    statement = "Cleanup deletes Pages and files only after their grace period has elapsed."
    writes = [ref.component("store").state("page_catalog")]
    preserves = [ref.invariant("expiry_masking")]
    errors = {
        cleanup_failed = "The server logs the failure and returns no deleted count to the admin."
    }
}

ael.Operation(ref.component("store"), "manage_keys") {
    title = "Persist and revoke keys"
    statement = "Key storage creates, lists, looks up, and revokes hashed API keys with creation and revocation times."
    reads = [ref.component("store").state("api_keys")]
    writes = [ref.component("store").state("api_keys")]
    preserves = [ref.invariant("credential_integrity")]
    errors = {
        not_found = "Revoking an unknown key reports 404 while lookups fail authentication."
    }
}

ael.Operation(ref.component("publish"), "publish_page") {
    title = "Publish a Page"
    statement = "Publishing validates HTML, TTL, password, and slug rules before persisting the Page and returning its result."
    calls = [
        ref.component("auth").operation("validate_slug"),
        ref.component("auth").operation("hash_password"),
        ref.component("auth").operation("generate_credentials"),
        ref.component("store").operation("create_or_reclaim_page"),
        ref.component("store").operation("create_page"),
    ]
    preserves = [ref.invariant("active_slug_unique"), ref.invariant("reclaim_policy")]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug"), ref.requirement("password_protect")]
    errors = {
        empty_html = "Rejected with HTTP 400 and nothing is persisted."
        too_large = "Rejected with HTTP 413 and nothing is persisted."
        invalid_ttl = "Rejected with HTTP 400 before expiry is computed."
        ttl_too_large = "Rejected with HTTP 400 before persistence."
        password = "Rejected with HTTP 400 when argon2id hashing fails or the password exceeds 1024 characters."
        invalid_slug = "Rejected with HTTP 400 before any store call."
        reserved_slug = "Rejected with HTTP 400 before any store call."
        slug_exists = "Custom slug conflicts map to HTTP 409 and are never retried."
        slug_exhausted = "Eight random collisions map to HTTP 500 slug allocation failure."
        store = "Persistence failures map to HTTP 500 without exposing internals."
    }
}

ael.Operation(ref.component("publish"), "update_page") {
    title = "Update a Page"
    statement = "Update validates content and TTL, preserves identity, and writes changed metadata and HTML through the store."
    calls = [ref.component("store").operation("update_page")]
    preserves = [ref.invariant("update_identity")]
    satisfies = [ref.requirement("update_page")]
    errors = {
        empty_html = "Rejected with HTTP 400 and nothing is updated."
        too_large = "Rejected with HTTP 413 and nothing is updated."
        invalid_ttl = "Rejected with HTTP 400 before persistence."
        ttl_conflict = "Permanent with explicit TTL maps to HTTP 400."
        ttl_too_large = "Rejected with HTTP 400 before persistence."
        not_found = "The HTTP layer returns 404 when the Page vanished."
        expired = "The HTTP layer returns 409 and the old Page stays unchanged."
        store = "Persistence failures map to HTTP 500."
    }
}

ael.Operation(ref.component("pages"), "list_pages") {
    title = "List visible Pages"
    statement = "Listing scopes Pages to the caller ownership and presents them as wire records."
    calls = [ref.component("store").operation("list_pages")]
    preserves = [ref.invariant("ownership_masking"), ref.invariant("list_scoping")]
    errors = {
        list_failed = "The HTTP layer maps the wrapped error to HTTP 500 could not list pages."
    }
}

ael.Operation(ref.component("pages"), "expire_page") {
    title = "Expire a Page"
    statement = "Expiring authorizes the caller, masks foreign or invalid slugs, and marks an active Page expired."
    calls = [
        ref.component("store").operation("read_page"),
        ref.component("store").operation("expire_page"),
    ]
    preserves = [ref.invariant("ownership_masking")]
    satisfies = [ref.requirement("expire_delete")]
    errors = {
        not_found = "Malformed, missing, or foreign slugs map to HTTP 404 page not found."
        expired = "An already expired Page maps to HTTP 409 page already expired."
        expire_failed = "Store failures map to HTTP 500 could not expire page."
    }
}

ael.Operation(ref.component("pages"), "delete_page") {
    title = "Delete a Page"
    statement = "Deleting authorizes the caller, masks foreign or invalid slugs, and removes the Page."
    calls = [
        ref.component("store").operation("read_page"),
        ref.component("store").operation("delete_page"),
    ]
    preserves = [ref.invariant("ownership_masking")]
    satisfies = [ref.requirement("expire_delete")]
    errors = {
        not_found = "Malformed, missing, or foreign slugs map to HTTP 404 page not found."
        delete_failed = "Store failures map to HTTP 500 could not delete page."
    }
}

ael.Operation(ref.component("pages"), "load_page") {
    title = "Load an authorized live Page"
    statement = "Loading authorizes the caller and returns only a live Page, rejecting expired Pages."
    calls = [ref.component("store").operation("read_page")]
    preserves = [ref.invariant("ownership_masking"), ref.invariant("expiry_masking")]
    satisfies = [ref.requirement("update_page")]
    errors = {
        not_found = "Foreign, invalid, or missing slugs map to HTTP 404."
        expired = "Expired Pages map to HTTP 409 page already expired."
        load_failed = "Store failures map to HTTP 500 could not load page."
    }
}

ael.Operation(ref.component("server"), "authenticate") {
    title = "Authenticate API callers"
    statement = "Authentication accepts the admin key or a non-revoked publisher key and maps callers to identities."
    preserves = [ref.invariant("credential_integrity")]
    errors = {
        unauthorized = "Missing or invalid keys map to HTTP 401 missing or invalid API key."
        forbidden = "Publisher keys on admin endpoints map to HTTP 403 admin key required."
    }
}

ael.Operation(ref.component("server"), "handle_publish") {
    title = "Serve publish endpoint"
    interface = ref.interface("wire_api")
    statement = "The publish endpoint authenticates, rate-limits, decodes JSON, and maps publish results to HTTP responses."
    calls = [
        ref.component("server").operation("authenticate"),
        ref.component("publish").operation("publish_page"),
    ]
    writes = [ref.component("server").state("rate_windows")]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug"), ref.requirement("rate_limits")]
    errors = {
        unauthorized = "Missing or invalid keys map to HTTP 401."
        rate_limited = "Exceeding the hourly quota maps to HTTP 429 with Retry-After."
        payload_too_large = "Oversized bodies map to HTTP 413 page is too large."
        bad_request = "Invalid JSON maps to HTTP 400 invalid JSON body."
        conflict = "Active slug conflict maps to HTTP 409 slug already exists."
        server_error = "Slug exhaustion and persistence failures map to HTTP 500."
    }
}

ael.Operation(ref.component("server"), "handle_update") {
    title = "Serve update endpoint"
    interface = ref.interface("wire_api")
    statement = "The update endpoint authenticates, loads an authorized live Page, and maps update outcomes to HTTP."
    calls = [
        ref.component("server").operation("authenticate"),
        ref.component("pages").operation("load_page"),
        ref.component("publish").operation("update_page"),
    ]
    writes = [ref.component("server").state("rate_windows")]
    satisfies = [ref.requirement("update_page"), ref.requirement("rate_limits")]
    errors = {
        unauthorized = "Missing or invalid keys map to HTTP 401."
        rate_limited = "Exceeding the hourly quota maps to HTTP 429 with Retry-After."
        not_found = "Foreign, invalid, or missing slugs map to HTTP 404."
        conflict = "Expired Pages map to HTTP 409 page already expired."
        bad_request = "Validation and TTL conflicts map to HTTP 400."
    }
}

ael.Operation(ref.component("server"), "handle_manage_pages") {
    title = "Serve page management endpoints"
    interface = ref.interface("wire_api")
    statement = "Management endpoints authenticate callers, validate paging, and map page management errors to HTTP statuses."
    calls = [
        ref.component("server").operation("authenticate"),
        ref.component("pages").operation("list_pages"),
        ref.component("pages").operation("expire_page"),
        ref.component("pages").operation("delete_page"),
    ]
    satisfies = [ref.requirement("expire_delete"), ref.requirement("manage_keys")]
    errors = {
        unauthorized = "Missing or invalid keys map to HTTP 401."
        bad_paging = "Limit outside 1-500 or negative offset maps to HTTP 400."
        not_found = "Foreign, invalid, or missing slugs map to HTTP 404."
        conflict = "Re-expiring an expired Page maps to HTTP 409."
        server_error = "Store failures map to HTTP 500 with the module message."
    }
}

ael.Operation(ref.component("server"), "handle_admin") {
    title = "Serve admin endpoints"
    interface = ref.interface("wire_api")
    statement = "Admin endpoints require the admin key to read stats, clean up pages, and manage publisher keys."
    calls = [
        ref.component("server").operation("authenticate"),
        ref.component("store").operation("manage_keys"),
        ref.component("store").operation("cleanup_pages"),
    ]
    satisfies = [ref.requirement("manage_keys"), ref.requirement("expire_delete")]
    errors = {
        unauthorized = "Missing or invalid keys map to HTTP 401."
        forbidden = "Publisher keys map to HTTP 403 admin key required."
        bad_request = "Invalid JSON, blank or long names, unsupported roles, and bad key ids map to HTTP 400."
        not_found = "Revoking an unknown key maps to HTTP 404."
    }
}

ael.Operation(ref.component("server"), "serve_page") {
    title = "Serve a public Page"
    statement = "Serving returns Page HTML, password form, 410 expired page, or 404 after grace."
    calls = [
        ref.component("auth").operation("validate_slug"),
        ref.component("auth").operation("hash_password"),
        ref.component("auth").operation("sign_session"),
        ref.component("store").operation("read_page"),
    ]
    writes = [ref.component("server").state("rate_windows")]
    preserves = [
        ref.invariant("expiry_masking"),
        ref.invariant("cookie_binding"),
        ref.invariant("no_store_headers"),
    ]
    satisfies = [ref.requirement("password_protect"), ref.requirement("expire_delete")]
    errors = {
        not_found = "Invalid slugs, missing Pages, and post-grace Pages map to HTTP 404."
        expired = "Expired Pages inside grace render HTTP 410 Gone."
        unauthorized = "Protected Pages render the password form with HTTP 401."
        rate_limited = "Too many password attempts render the form with HTTP 429."
    }
}

ael.Operation(ref.component("server"), "serve_http") {
    title = "Serve HTTP with lifecycle"
    statement = "The server composes routes with security headers, panic recovery, and periodic cleanup until shutdown."
    satisfies = [ref.requirement("cli_and_server")]
}

ael.Operation(ref.component("client"), "request") {
    title = "Send authenticated API request"
    interface = ref.interface("wire_api")
    statement = "The client signs requests with bearer keys and maps non-success responses to typed errors."
    errors = {
        no_key = "Commands fail before sending when the required key is missing."
        http_error = "Non-success responses become client Error values carrying status and message."
        decode_error = "Malformed success bodies bubble up as JSON decode errors."
    }
}

ael.Operation(ref.component("client"), "publish_page") {
    title = "Client publish request"
    statement = "The client publishes HTML through the JSON page endpoint and decodes the publish response."
    calls = [ref.component("client").operation("request")]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug")]
}

ael.Operation(ref.component("client"), "update_page") {
    title = "Client update request"
    statement = "The client sends in-place Page updates and decodes the resulting publish response."
    calls = [ref.component("client").operation("request")]
    satisfies = [ref.requirement("update_page")]
}

ael.Operation(ref.component("client"), "manage_pages") {
    title = "Client page management"
    statement = "The client lists, expires, deletes, and probes Pages through HTTP endpoints."
    calls = [ref.component("client").operation("request")]
    satisfies = [ref.requirement("expire_delete")]
}

ael.Operation(ref.component("client"), "admin_api") {
    title = "Client admin requests"
    statement = "The client calls admin endpoints with the admin key for stats, cleanup, and key management."
    calls = [ref.component("client").operation("request")]
    satisfies = [ref.requirement("manage_keys")]
}

ael.Operation(ref.component("cli"), "run") {
    title = "Dispatch CLI commands"
    statement = "The CLI dispatches subcommands and parses flags interspersed with positional arguments."
    errors = {
        unknown_command = "The process exits non-zero with an unknown command message."
        usage = "Invalid arguments return usage errors to the caller."
    }
}

ael.Operation(ref.component("cli"), "publish_command") {
    title = "Publish command"
    statement = "The publish command validates local slug and TTL input, reads HTML, and prints URL, metadata, or JSON."
    calls = [
        ref.component("auth").operation("validate_slug"),
        ref.component("client").operation("publish_page"),
    ]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug"), ref.requirement("password_protect")]
    errors = {
        ttl_conflict = "Permanent with explicit TTL is rejected before reading HTML."
        invalid_slug = "Local slug validation rejects invalid and reserved slugs before calling the server."
        ttl_invalid = "Negative, fractional, or malformed TTL values are rejected."
    }
}

ael.Operation(ref.component("cli"), "update_command") {
    title = "Update command"
    statement = "The update command resolves a slug or URL, validates TTL, and sends an in-place update."
    calls = [ref.component("client").operation("update_page")]
    satisfies = [ref.requirement("update_page")]
    errors = {
        invalid_page = "A reference that is neither a valid slug nor a URL with a valid slug is rejected."
        ttl_invalid = "Permanent with TTL, zero TTL for update, or malformed TTL input is rejected."
    }
}

ael.Operation(ref.component("cli"), "manage_commands") {
    title = "List, open, expire, delete commands"
    statement = "Management commands list, open, expire, and delete Pages with table and JSON output."
    calls = [ref.component("client").operation("manage_pages")]
    satisfies = [ref.requirement("expire_delete")]
    errors = {
        bad_paging = "Limit outside 1-500 or negative offset is rejected locally."
        expired = "Open reports that the page has expired on HTTP 410."
        not_found = "Open reports that the page was not found on HTTP 404."
    }
}

ael.Operation(ref.component("cli"), "admin_commands") {
    title = "Admin commands"
    statement = "Admin commands create, list, and revoke keys, show stats, and trigger cleanup."
    calls = [ref.component("client").operation("admin_api")]
    satisfies = [ref.requirement("manage_keys")]
    errors = {
        missing_name = "Key creation requires a non-empty name flag."
        invalid_id = "Key revocation requires a positive numeric id."
    }
}

ael.Operation(ref.component("cli"), "config_commands") {
    title = "Client configuration commands"
    statement = "Config commands persist server and keys atomically with private permissions and resolve credential precedence."
    reads = [ref.component("cli").state("client_config")]
    writes = [ref.component("cli").state("client_config")]
    errors = {
        invalid_url = "Server setting requires an absolute http(s) URL."
        empty_key = "Key settings reject empty values."
        write_failed = "Config save failures surface to the command."
    }
}

ael.Operation(ref.component("cli"), "server_commands") {
    title = "Init and serve commands"
    statement = "Server commands initialize configuration and run HTTP serving with cleanup and graceful shutdown."
    calls = [
        ref.component("config").operation("write_new_config"),
        ref.component("config").operation("load_config"),
        ref.component("store").operation("open_store"),
        ref.component("server").operation("serve_http"),
    ]
    satisfies = [ref.requirement("cli_and_server")]
}

ael.Operation(ref.component("cli_entry"), "main") {
    title = "Run flyer process"
    statement = "The main entry point runs the CLI and exits non-zero when a command fails."
    calls = [ref.component("cli").operation("run")]
    errors = {
        command_failed = "The process prints the error to stderr and exits with status 1."
    }
}

ael.Flow("publish_flow") {
    title = "Publish request pipeline"
    statement = "A publish request authenticates, validates rules, persists HTML atomically, and returns the Page URL."
    mode = "pipeline"
    trigger = ref.component("server").operation("handle_publish")
    steps = [
        ref.component("server").operation("handle_publish"),
        ref.component("publish").operation("publish_page"),
        ref.component("auth").operation("validate_slug"),
        ref.component("store").operation("create_or_reclaim_page"),
        ref.component("store").operation("create_page"),
    ]
    satisfies = [ref.requirement("publish_html"), ref.requirement("custom_slug")]
    preserves = [ref.invariant("active_slug_unique"), ref.invariant("reclaim_policy"), ref.invariant("atomic_page_write")]
}

ael.Flow("update_flow") {
    title = "In-place update pipeline"
    statement = "An update authenticates ownership, validates new HTML and TTL, then replaces content while preserving identity."
    mode = "pipeline"
    trigger = ref.component("server").operation("handle_update")
    steps = [
        ref.component("server").operation("handle_update"),
        ref.component("pages").operation("load_page"),
        ref.component("publish").operation("update_page"),
        ref.component("store").operation("update_page"),
    ]
    satisfies = [ref.requirement("update_page")]
    preserves = [ref.invariant("update_identity"), ref.invariant("atomic_page_write")]
}

ael.Flow("password_unlock_flow") {
    title = "Password unlock pipeline"
    statement = "A protected Page prompts for a password, verifies it, sets a bound cookie, and serves HTML."
    mode = "pipeline"
    trigger = ref.component("server").operation("serve_page")
    steps = [
        ref.component("server").operation("serve_page"),
        ref.component("auth").operation("hash_password"),
        ref.component("auth").operation("sign_session"),
    ]
    satisfies = [ref.requirement("password_protect")]
    preserves = [ref.invariant("cookie_binding")]
}

ael.Flow("expired_cleanup_flow") {
    title = "Periodic expired cleanup"
    statement = "A periodic cleanup removes only Pages whose grace period after expiry has elapsed."
    mode = "loop"
    trigger = ref.component("store").operation("cleanup_pages")
    watches = [ref.component("store").state("page_catalog")]
    steps = [ref.component("store").operation("cleanup_pages")]
    preserves = [ref.invariant("expiry_masking")]
}

ael.Decision("module_error_seams") {
    title = "Transport-free domain modules"
    statement = "Publish and pages modules return sentinel errors while HTTP adapters own status codes and messages."
    rationale = "Domain rules stay testable without HTTP, with one adapter place mapping each error mode to a status code and user-visible message."
    governs = [
        ref.component("publish"),
        ref.component("pages"),
        ref.component("server"),
        ref.component("publish").operation("publish_page"),
        ref.component("pages").operation("expire_page"),
    ]
}

ael.Decision("persistence_behind_interfaces") {
    title = "Persistence behind interfaces"
    statement = "Publish and pages depend on small persistence interfaces while store implements SQLite and file storage."
    rationale = "Domain rules can be tested with in-memory adapters without duplicating SQLite or HTTP behavior."
    governs = [
        ref.component("publish"),
        ref.component("pages"),
        ref.component("store"),
        ref.component("store").operation("create_page"),
        ref.component("store").operation("update_page"),
    ]
}

ael.Decision("sqlite_single_writer") {
    title = "Single SQLite writer"
    statement = "The store opens one SQLite connection with WAL, busy timeout, and foreign keys enabled."
    rationale = "Serializing metadata writes through one connection avoids lock contention and keeps file and row updates ordered."
    governs = [
        ref.component("store"),
        ref.component("store").state("page_catalog"),
        ref.component("store").operation("open_store"),
    ]
}

ael.Decision("atomic_file_replace") {
    title = "Atomic page file replacement"
    statement = "Page HTML is written to a synced temporary file then linked or renamed into the pages directory."
    rationale = "Readers see either the previous complete file or the next complete file, and a conflict cannot overwrite an active Page."
    governs = [
        ref.component("store"),
        ref.component("store").state("page_catalog"),
        ref.component("store").operation("create_page"),
        ref.component("store").operation("create_or_reclaim_page"),
        ref.component("store").operation("update_page"),
    ]
}

ael.Decision("reclaim_grace_policy") {
    title = "Slug reclaim grace policy"
    statement = "Active slugs conflict, grace-period reclaims require owner or admin, later reclaims accept any key."
    rationale = "Owners retain a recovery window after expiry while abandoned slugs return to the shared namespace."
    governs = [
        ref.requirement("custom_slug"),
        ref.invariant("active_slug_unique"),
        ref.invariant("reclaim_policy"),
        ref.component("store").operation("create_or_reclaim_page"),
    ]
}

ael.Decision("cookie_signing") {
    title = "HMAC-signed password cookies"
    statement = "Password sessions use HMAC-signed cookies binding slug and expiry instead of server-side session storage."
    rationale = "Cookie verification needs no server session storage and survives restarts using the configured session secret."
    governs = [
        ref.component("auth"),
        ref.component("server"),
        ref.invariant("cookie_binding"),
        ref.component("auth").operation("sign_session"),
    ]
}

ael.Decision("argon2id_passwords") {
    title = "Argon2id password hashing"
    statement = "Page passwords are stored as salted argon2id hashes with parameters embedded in the encoded string."
    rationale = "Memory-hard hashing with embedded parameters keeps verification compatible while allowing future parameter increases."
    governs = [
        ref.component("auth"),
        ref.constraint("password_format"),
        ref.component("auth").operation("hash_password"),
    ]
}

ael.Decision("hashed_api_keys") {
    title = "Hashed API key storage"
    statement = "The server stores SHA-256 hashes of publisher API keys and compares admin keys in constant time."
    rationale = "A leaked database cannot reveal usable keys, and constant-time comparison reduces timing exposure."
    governs = [
        ref.component("auth"),
        ref.component("server"),
        ref.component("store"),
        ref.invariant("credential_integrity"),
        ref.component("server").operation("authenticate"),
    ]
}

ael.Decision("uncached_noindex_serving") {
    title = "Uncached noindex page serving"
    statement = "Served Pages send noindex and no-store headers with a zero modification time."
    rationale = "Updated HTML must never be answered from stale caches or 304 responses keyed on old metadata."
    governs = [
        ref.component("server"),
        ref.invariant("no_store_headers"),
        ref.component("server").operation("serve_page"),
    ]
}

ael.Decision("layered_package_boundaries") {
    title = "Layered Go package boundaries"
    statement = "Entry and transport packages depend on domain and persistence packages while foundation packages stay independent."
    rationale = "Keeping api, auth, and config free of runtime imports lets client and server share them without pulling in storage or HTTP."
    governs = [
        ref.component("api"),
        ref.component("auth"),
        ref.component("config"),
        ref.component("store"),
        ref.component("publish"),
        ref.component("pages"),
        ref.component("client"),
        ref.component("server"),
        ref.component("cli"),
    ]
}

ael.Assumption("local_pages_directory") {
    title = "Pages directory is process-local"
    statement = "The pages directory is local to one server process so link and rename operations stay atomic."
    description = "The store relies on local filesystem link and rename semantics for Page files."
    if_broken = "Two hosts writing the same pages directory could lose or overwrite Page files."
    status = "active"
}

ael.Assumption("trusted_forwarded_for") {
    title = "Proxy sets forwarded addresses"
    statement = "Deployments run behind a proxy that sets X-Forwarded-For for password rate limiting."
    description = "The server trusts the first X-Forwarded-For value without checking a trusted proxy list."
    if_broken = "Direct clients can spoof X-Forwarded-For to evade the password attempt limit or throttle another address."
    status = "active"
}

ael.Assumption("fsync_survives_power_loss") {
    title = "Synced files survive power loss"
    statement = "Syncing temporary files before rename persists their contents across host power loss."
    description = "The store syncs file content but does not sync the pages directory or SQLite WAL directory."
    if_broken = "Acknowledged Page updates could be lost or truncated after a crash."
    status = "active"
}

impl.Bind(ref.component("api")) {
    owns = [impl.glob("internal/api/**")]
}

impl.Bind(ref.component("auth")) {
    owns = [impl.glob("internal/auth/**")]
}

impl.Bind(ref.component("config")) {
    owns = [impl.glob("internal/config/**")]
}

impl.Bind(ref.component("store")) {
    owns = [impl.glob("internal/store/**")]
}

impl.Bind(ref.component("publish")) {
    owns = [impl.glob("internal/publish/**")]
}

impl.Bind(ref.component("pages")) {
    owns = [impl.glob("internal/pages/**")]
}

impl.Bind(ref.component("server")) {
    owns = [impl.glob("internal/server/**")]
}

impl.Bind(ref.component("client")) {
    owns = [impl.glob("internal/client/**")]
}

impl.Bind(ref.component("cli")) {
    owns = [impl.glob("internal/cli/**")]
}

impl.Bind(ref.component("cli_entry")) {
    owns = [impl.glob("cmd/flyer/**")]
}

impl.Bind(ref.component("e2e")) {
    owns = [impl.glob("test/e2e/**")]
}

impl.Bind(ref.component("npm_launcher")) {
    owns = [impl.glob("npm/**")]
}

impl.Bind(ref.invariant("active_slug_unique")) {
    verified_by = [
        impl.symbol("TestDuplicateSlugDoesNotOverwrite", file = "internal/store/store_test.go"),
        impl.symbol("TestCreateOrReclaimPage", file = "internal/store/store_test.go"),
        impl.symbol("TestCustomSlugPublish"),
        impl.symbol("TestCustomSlugConflict", file = "test/e2e/slug_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test races two publishers for one custom slug, so a check-then-write interleaving is unverified."}]
}

impl.Bind(ref.invariant("reclaim_policy")) {
    verified_by = [
        impl.symbol("TestCreateOrReclaimPage", file = "internal/store/store_test.go"),
        impl.symbol("TestCustomSlugReuseWithinGrace", file = "test/e2e/slug_test.go"),
    ]
    unverified = [impl.Gap {reason = "No concurrency test races two reclaimers for the same expired slug."}]
}

impl.Bind(ref.invariant("update_identity")) {
    verified_by = [
        impl.symbol("TestUpdatePage", file = "internal/store/store_test.go"),
        impl.symbol("TestUpdateRules"),
        impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go"),
    ]
}

impl.Bind(ref.invariant("expiry_masking")) {
    verified_by = [
        impl.symbol("TestExpiredPage"),
        impl.symbol("TestCleanupHonorsGrace", file = "internal/store/store_test.go"),
        impl.symbol("TestExpiryAndCleanup", file = "test/e2e/publish_test.go"),
        impl.symbol("TestUpdateOwnershipAndExpiry", file = "test/e2e/update_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test pins the exact expires_at plus grace_period instant where 410 turns into 404."}]
}

impl.Bind(ref.invariant("ownership_masking")) {
    verified_by = [
        impl.symbol("TestExpireMasksForeignPageAsNotFound"),
        impl.symbol("TestDeleteMasksForeignPageAsNotFound"),
        impl.symbol("TestListVisibility"),
        impl.symbol("TestPageManagementHTTP"),
        impl.symbol("TestAuthAndOwnership", file = "test/e2e/manage_test.go"),
    ]
}

impl.Bind(ref.invariant("atomic_page_write")) {
    verified_by = [
        impl.symbol("TestDuplicateSlugDoesNotOverwrite", file = "internal/store/store_test.go"),
        impl.symbol("TestUpdatePage", file = "internal/store/store_test.go"),
        impl.symbol("TestConcurrentPublish", file = "test/e2e/manage_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test injects a failure between file rename and transaction commit or simulates power loss."}]
}

impl.Bind(ref.invariant("credential_integrity")) {
    verified_by = [
        impl.symbol("TestPasswordHashVerify"),
        impl.symbol("TestSlugAndKeyShapes"),
        impl.symbol("TestKeys", file = "internal/server/server_test.go"),
        impl.symbol("TestPublishRequiresKey"),
        impl.symbol("TestKeys", file = "internal/store/store_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test asserts that stored databases contain no plaintext API key or that key comparison runs in constant time."}]
}

impl.Bind(ref.invariant("cookie_binding")) {
    verified_by = [
        impl.symbol("TestSignerBindsSlugAndExpiry"),
        impl.symbol("TestPasswordPage"),
    ]
    unverified = [impl.Gap {reason = "No test asserts the signed cookie expiry is capped at the Page expiry or rejects a tampered cookie against a real server."}]
}

impl.Bind(ref.invariant("list_scoping")) {
    verified_by = [
        impl.symbol("TestListVisibility"),
        impl.symbol("TestPageManagementHTTP"),
        impl.symbol("TestAuthAndOwnership", file = "test/e2e/manage_test.go"),
    ]
}

impl.Bind(ref.invariant("no_store_headers")) {
    verified_by = [
        impl.symbol("TestPublishAndServe"),
        impl.symbol("TestUpdatePasswordAndConditionalGet", file = "test/e2e/update_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test asserts Cache-Control no-store or X-Robots-Tag on the password form and expired responses."}]
}

impl.Bind(ref.measure("upload_bytes")) {
    verified_by = [
        impl.symbol("TestHTMLRules"),
        impl.symbol("TestUploadLimit"),
    ]
}

impl.Bind(ref.measure("publish_requests")) {
    verified_by = [
        impl.symbol("TestRateLimit"),
        impl.symbol("TestPublishRateLimit", file = "test/e2e/publish_test.go"),
    ]
}


impl.Bind(ref.component("auth").operation("validate_slug")) {
    code = [impl.symbol("ValidSlug"), impl.symbol("IsReservedSlug")]
    verified_by = [
        impl.symbol("TestValidSlug", file = "internal/auth/auth_test.go"),
        impl.symbol("TestReservedSlugs", file = "internal/auth/auth_test.go"),
    ]
}


impl.Bind(ref.component("auth").operation("hash_password")) {
    code = [impl.symbol("HashPassword"), impl.symbol("VerifyPassword")]
    verified_by = [impl.symbol("TestPasswordHashVerify", file = "internal/auth/auth_test.go")]
}


impl.Bind(ref.component("auth").operation("generate_credentials")) {
    code = [impl.symbol("NewSlug"), impl.symbol("NewAPIKey"), impl.symbol("HashKey")]
    verified_by = [impl.symbol("TestSlugAndKeyShapes", file = "internal/auth/auth_test.go")]
}


impl.Bind(ref.component("auth").operation("sign_session")) {
    code = [impl.symbol("Signer::Sign"), impl.symbol("Signer::Verify"), impl.symbol("CookieExpiry")]
    verified_by = [impl.symbol("TestSignerBindsSlugAndExpiry", file = "internal/auth/auth_test.go")]
    unverified = [impl.Gap {reason = "No test asserts CookieExpiry caps the session at the Page expiry, so a cookie outliving its Page would pass."}]
}


impl.Bind(ref.component("config").operation("load_config")) {
    code = [impl.symbol("Load"), impl.symbol("Config::Validate"), impl.symbol("applyDefaults")]
    verified_by = [
        impl.symbol("TestWriteNewAndLoad", file = "internal/config/config_test.go"),
        impl.symbol("TestServeWithoutConfigFails", file = "test/e2e/lifecycle_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test covers every Validate rejection branch such as short session_secret or max_ttl below default_ttl."}]
}


impl.Bind(ref.component("config").operation("write_new_config")) {
    code = [impl.symbol("WriteNew"), impl.symbol("RandomToken")]
    verified_by = [
        impl.symbol("TestWriteNewAndLoad", file = "internal/config/config_test.go"),
        impl.symbol("TestInitServerWritesPrivateConfig", file = "test/e2e/lifecycle_test.go"),
    ]
}


impl.Bind(ref.component("store").operation("open_store")) {
    code = [impl.symbol("Open"), impl.symbol("Store::migrate")]
    verified_by = [impl.symbol("TestPageLifecycle", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("store").operation("create_page")) {
    code = [impl.symbol("Store::CreatePage"), impl.symbol("Store::writeTempPage")]
    verified_by = [
        impl.symbol("TestPageLifecycle", file = "internal/store/store_test.go"),
        impl.symbol("TestDuplicateSlugDoesNotOverwrite", file = "internal/store/store_test.go"),
        impl.symbol("TestPagePersistsAcrossRestart", file = "test/e2e/lifecycle_test.go"),
    ]
}


impl.Bind(ref.component("store").operation("create_or_reclaim_page")) {
    code = [impl.symbol("Store::CreateOrReclaimPage")]
    verified_by = [
        impl.symbol("TestCreateOrReclaimPage", file = "internal/store/store_test.go"),
        impl.symbol("TestCustomSlugReuseWithinGrace", file = "test/e2e/slug_test.go"),
        impl.symbol("TestCustomSlugConflict", file = "test/e2e/slug_test.go"),
    ]
    unverified = [impl.Gap {reason = "No concurrency test races two reclaimers for the same expired slug, so lost-update interleavings remain unverified."}]
}


impl.Bind(ref.component("store").operation("update_page")) {
    code = [impl.symbol("Store::UpdatePage")]
    verified_by = [
        impl.symbol("TestUpdatePage", file = "internal/store/store_test.go"),
        impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateOwnershipAndExpiry", file = "test/e2e/update_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test injects a failure between file rename and transaction commit, so a crash in that window is not covered."}]
}


impl.Bind(ref.component("store").operation("read_page")) {
    code = [impl.symbol("Store::GetPage"), impl.symbol("Store::OpenPage")]
    verified_by = [impl.symbol("TestPageLifecycle", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("store").operation("list_pages")) {
    code = [impl.symbol("Store::ListPages")]
    verified_by = [impl.symbol("TestListPagesByOwner", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("store").operation("expire_page")) {
    code = [impl.symbol("Store::ExpirePage")]
    verified_by = [impl.symbol("TestExpirePage", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("store").operation("delete_page")) {
    code = [impl.symbol("Store::DeletePage")]
    verified_by = [impl.symbol("TestPageLifecycle", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("store").operation("cleanup_pages")) {
    code = [impl.symbol("Store::Cleanup")]
    verified_by = [
        impl.symbol("TestCleanupHonorsGrace", file = "internal/store/store_test.go"),
        impl.symbol("TestExpiryAndCleanup", file = "test/e2e/publish_test.go"),
    ]
}


impl.Bind(ref.component("store").operation("manage_keys")) {
    code = [
        impl.symbol("Store::CreateKey"),
        impl.symbol("Store::ListKeys"),
        impl.symbol("Store::GetKeyByHash"),
        impl.symbol("Store::RevokeKey"),
    ]
    verified_by = [impl.symbol("TestKeys", file = "internal/store/store_test.go")]
}


impl.Bind(ref.component("publish").operation("publish_page")) {
    code = [impl.symbol("Publisher::Publish")]
    verified_by = [
        impl.symbol("TestTTLAndPermanentRules"),
        impl.symbol("TestHTMLRules"),
        impl.symbol("TestPasswordRules"),
        impl.symbol("TestSlugAllocation"),
        impl.symbol("TestCustomSlugPublish"),
        impl.symbol("TestPublishFileStdoutAndPage", file = "test/e2e/publish_test.go"),
        impl.symbol("TestCustomSlugLifecycle", file = "test/e2e/slug_test.go"),
    ]
}


impl.Bind(ref.component("publish").operation("update_page")) {
    code = [
        impl.symbol("Publisher::Update"),
        impl.symbol("Publisher::updateExpiry"),
        impl.symbol("Publisher::validateHTML"),
        impl.symbol("Publisher::validateTTL"),
    ]
    verified_by = [
        impl.symbol("TestUpdateRules"),
        impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateTitleTTLAndPermanent", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateValidation", file = "test/e2e/update_test.go"),
    ]
}


impl.Bind(ref.component("pages").operation("list_pages")) {
    code = [impl.symbol("Manager::List"), impl.symbol("Manager::wirePage")]
    verified_by = [
        impl.symbol("TestListVisibility"),
        impl.symbol("TestListMapsPagesToWireTypes"),
        impl.symbol("TestListStoreError"),
        impl.symbol("TestListOutputAndPagination", file = "test/e2e/manage_test.go"),
        impl.symbol("TestAuthAndOwnership", file = "test/e2e/manage_test.go"),
    ]
}


impl.Bind(ref.component("pages").operation("expire_page")) {
    code = [impl.symbol("Manager::Expire"), impl.symbol("Manager::authorize"), impl.symbol("canManage")]
    verified_by = [
        impl.symbol("TestExpirePage", file = "internal/pages/pages_test.go"),
        impl.symbol("TestExpireAdminCanManageAnyPage"),
        impl.symbol("TestExpireMasksForeignPageAsNotFound"),
        impl.symbol("TestExpireUnknownOrInvalidSlug"),
        impl.symbol("TestExpireStoreErrorModes"),
    ]
}


impl.Bind(ref.component("pages").operation("delete_page")) {
    code = [impl.symbol("Manager::Delete")]
    verified_by = [
        impl.symbol("TestDeletePage"),
        impl.symbol("TestDeleteAdminCanManageAnyPage"),
        impl.symbol("TestDeleteMasksForeignPageAsNotFound"),
        impl.symbol("TestDeleteUnknownOrInvalidSlug"),
        impl.symbol("TestDeleteStoreErrorModes"),
    ]
}


impl.Bind(ref.component("pages").operation("load_page")) {
    code = [impl.symbol("Manager::Load")]
    verified_by = [
        impl.symbol("TestUpdateOwnershipAndExpiry", file = "test/e2e/update_test.go"),
        impl.symbol("TestCustomSlugConflict", file = "test/e2e/slug_test.go"),
    ]
}


impl.Bind(ref.component("server").operation("authenticate")) {
    code = [impl.symbol("Server::authenticate"), impl.symbol("Server::requireAdmin")]
    verified_by = [
        impl.symbol("TestPublishRequiresKey"),
        impl.symbol("TestKeys", file = "internal/server/server_test.go"),
        impl.symbol("TestPageManagementHTTP"),
    ]
}


impl.Bind(ref.component("server").operation("handle_publish")) {
    code = [impl.symbol("Server::handlePublish"), impl.symbol("publishHTTPError")]
    verified_by = [
        impl.symbol("TestPublishAndServe"),
        impl.symbol("TestPublishRequiresKey"),
        impl.symbol("TestMalformedPublish"),
        impl.symbol("TestUploadLimit"),
        impl.symbol("TestRateLimit"),
        impl.symbol("TestCustomSlugConflict", file = "test/e2e/slug_test.go"),
        impl.symbol("TestPublishValidation", file = "test/e2e/publish_test.go"),
    ]
}


impl.Bind(ref.component("server").operation("handle_update")) {
    code = [impl.symbol("Server::handleUpdatePage")]
    verified_by = [
        impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateOwnershipAndExpiry", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateValidation", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateTitleTTLAndPermanent", file = "test/e2e/update_test.go"),
    ]
}


impl.Bind(ref.component("server").operation("handle_manage_pages")) {
    code = [
        impl.symbol("Server::handleListPages"),
        impl.symbol("Server::handleExpirePage"),
        impl.symbol("Server::handleDeletePage"),
        impl.symbol("pageListParams"),
        impl.symbol("pageHTTPError"),
        impl.symbol("pageCaller"),
    ]
    verified_by = [
        impl.symbol("TestPageManagementHTTP"),
        impl.symbol("TestPageHTTPError"),
    ]
}


impl.Bind(ref.component("server").operation("handle_admin")) {
    code = [
        impl.symbol("Server::handleStats"),
        impl.symbol("Server::handleCleanup"),
        impl.symbol("Server::handleListKeys"),
        impl.symbol("Server::handleCreateKey"),
        impl.symbol("Server::handleRevokeKey"),
    ]
    verified_by = [
        impl.symbol("TestKeys", file = "internal/server/server_test.go"),
        impl.symbol("TestStatsAndKeys", file = "test/e2e/manage_test.go"),
    ]
}


impl.Bind(ref.component("server").operation("serve_page")) {
    code = [
        impl.symbol("Server::handlePage"),
        impl.symbol("Server::handlePasswordSubmit"),
        impl.symbol("Server::loadPage"),
        impl.symbol("Server::servePage"),
        impl.symbol("Server::renderExpired"),
        impl.symbol("Server::renderPassword"),
    ]
    verified_by = [
        impl.symbol("TestPublishAndServe"),
        impl.symbol("TestPasswordPage"),
        impl.symbol("TestExpiredPage"),
        impl.symbol("TestPermanentPage"),
        impl.symbol("TestUpdatePasswordAndConditionalGet", file = "test/e2e/update_test.go"),
        impl.symbol("TestCustomSlugPassword", file = "test/e2e/slug_test.go"),
    ]
}


impl.Bind(ref.component("server").operation("serve_http")) {
    code = [
        impl.symbol("New"),
        impl.symbol("Server::Handler"),
        impl.symbol("Server::securityHeaders"),
        impl.symbol("Server::recoverPanics"),
        impl.symbol("Server::routes"),
        impl.symbol("Server::StartCleanup"),
        impl.symbol("Server::cleanup"),
    ]
    verified_by = [
        impl.symbol("TestServeHealthRobotsAndSecurityHeaders", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestGracefulShutdown", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestServeWithoutConfigFails", file = "test/e2e/lifecycle_test.go"),
    ]
}


impl.Bind(ref.component("client").operation("request")) {
    code = [impl.symbol("Client::do"), impl.symbol("Error::Error")]
    verified_by = [
        impl.symbol("TestServerUnavailable", file = "test/e2e/manage_test.go"),
        impl.symbol("TestAuthAndOwnership", file = "test/e2e/manage_test.go"),
    ]
    unverified = [impl.Gap {reason = "No unit test covers non-JSON error bodies or response decode failures."}]
}


impl.Bind(ref.component("client").operation("publish_page")) {
    code = [impl.symbol("Client::Publish")]
    verified_by = [
        impl.symbol("TestPublishFileStdoutAndPage", file = "test/e2e/publish_test.go"),
        impl.symbol("TestCustomSlugLifecycle", file = "test/e2e/slug_test.go"),
    ]
}


impl.Bind(ref.component("client").operation("update_page")) {
    code = [impl.symbol("Client::Update")]
    verified_by = [impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go")]
}


impl.Bind(ref.component("client").operation("manage_pages")) {
    code = [
        impl.symbol("Client::ListPages"),
        impl.symbol("Client::ExpirePage"),
        impl.symbol("Client::DeletePage"),
        impl.symbol("Client::PageURL"),
        impl.symbol("Client::PageStatus"),
    ]
    verified_by = [
        impl.symbol("TestListOutputAndPagination", file = "test/e2e/manage_test.go"),
        impl.symbol("TestExpireCommand", file = "test/e2e/publish_test.go"),
        impl.symbol("TestOpenCommand", file = "test/e2e/manage_test.go"),
    ]
}


impl.Bind(ref.component("client").operation("admin_api")) {
    code = [
        impl.symbol("Client::Stats"),
        impl.symbol("Client::Cleanup"),
        impl.symbol("Client::ListKeys"),
        impl.symbol("Client::CreateKey"),
        impl.symbol("Client::RevokeKey"),
    ]
    verified_by = [impl.symbol("TestStatsAndKeys", file = "test/e2e/manage_test.go")]
}


impl.Bind(ref.component("cli").operation("run")) {
    code = [impl.symbol("Run"), impl.symbol("parseFlags"), impl.symbol("printUsage")]
    verified_by = [
        impl.symbol("TestParseFlagsInterspersed", file = "internal/cli/cli_test.go"),
        impl.symbol("TestServerUnavailable", file = "test/e2e/manage_test.go"),
    ]
    unverified = [impl.Gap {reason = "No test asserts usage text or the unknown-command path for every subcommand."}]
}


impl.Bind(ref.component("cli").operation("publish_command")) {
    code = [impl.symbol("cmdPublish"), impl.symbol("parseTTL"), impl.symbol("readHTML")]
    verified_by = [
        impl.symbol("TestParseTTL"),
        impl.symbol("TestPublishFileStdoutAndPage", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishJSON", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishStdinAndTitle", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishPermanent", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishTTL", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishPassword", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishValidation", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishRateLimit", file = "test/e2e/publish_test.go"),
        impl.symbol("TestPublishQRCode", file = "test/e2e/publish_test.go"),
        impl.symbol("TestCustomSlugLifecycle", file = "test/e2e/slug_test.go"),
        impl.symbol("TestCustomSlugValidation", file = "test/e2e/slug_test.go"),
        impl.symbol("TestDefaultSlugRemainsRandom", file = "test/e2e/slug_test.go"),
    ]
}


impl.Bind(ref.component("cli").operation("update_command")) {
    code = [impl.symbol("cmdUpdate"), impl.symbol("parsePageRef")]
    verified_by = [
        impl.symbol("TestParsePageRef"),
        impl.symbol("TestUpdateKeepsURLAndMetadata", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateTitleTTLAndPermanent", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateOwnershipAndExpiry", file = "test/e2e/update_test.go"),
        impl.symbol("TestUpdateValidation", file = "test/e2e/update_test.go"),
    ]
}


impl.Bind(ref.component("cli").operation("manage_commands")) {
    code = [
        impl.symbol("cmdList"),
        impl.symbol("cmdOpen"),
        impl.symbol("cmdExpire"),
        impl.symbol("cmdDelete"),
        impl.symbol("pageState"),
        impl.symbol("pageExpires"),
        impl.symbol("tableCell"),
        impl.symbol("browserCommand"),
    ]
    verified_by = [
        impl.symbol("TestPageState"),
        impl.symbol("TestTableCell"),
        impl.symbol("TestListOutputAndPagination", file = "test/e2e/manage_test.go"),
        impl.symbol("TestOpenCommand", file = "test/e2e/manage_test.go"),
        impl.symbol("TestOpenServerError"),
        impl.symbol("TestExpireCommand", file = "test/e2e/publish_test.go"),
    ]
}


impl.Bind(ref.component("cli").operation("admin_commands")) {
    code = [
        impl.symbol("cmdAdmin"),
        impl.symbol("cmdAdminKey"),
        impl.symbol("cmdAdminStats"),
        impl.symbol("cmdAdminCleanup"),
    ]
    verified_by = [impl.symbol("TestStatsAndKeys", file = "test/e2e/manage_test.go")]
}


impl.Bind(ref.component("cli").operation("config_commands")) {
    code = [
        impl.symbol("cmdConfig"),
        impl.symbol("maskKey"),
        impl.symbol("loadClientConfig"),
        impl.symbol("saveClientConfig"),
        impl.symbol("clientConfigPath"),
    ]
    verified_by = [
        impl.symbol("TestMaskKey"),
        impl.symbol("TestConfigCommands", file = "test/e2e/manage_test.go"),
        impl.symbol("TestResolveAPIKeyFallsBackToAdminEnv"),
        impl.symbol("TestResolveAPIKeyPrefersConfigPublisherOverAdminEnv"),
    ]
}


impl.Bind(ref.component("cli").operation("server_commands")) {
    code = [impl.symbol("cmdInitServer"), impl.symbol("cmdServe")]
    verified_by = [
        impl.symbol("TestInitServerWritesPrivateConfig", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestServeHealthRobotsAndSecurityHeaders", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestPagePersistsAcrossRestart", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestGracefulShutdown", file = "test/e2e/lifecycle_test.go"),
        impl.symbol("TestServeWithoutConfigFails", file = "test/e2e/lifecycle_test.go"),
    ]
}


impl.Bind(ref.component("cli_entry").operation("main")) {
    code = [impl.symbol("main")]
    verified_by = [impl.symbol("TestPublishFileStdoutAndPage", file = "test/e2e/publish_test.go")]
    unverified = [impl.Gap {reason = "Only E2E binary tests exercise main, and not every command error is asserted to map to exit status."}]
}
