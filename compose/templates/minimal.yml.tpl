service:
  name: minimal
  host: "0.0.0.0"
  port: "3045"
  version: "0.0.1"
  environment: "development"
  server_key: "__MINIMAL_KEY__"
  log_level: "debug"
  debug_mode: true
  otel_endpoint: "localhost:4317"
  strict_local_host: false
  trusted_proxies: []
  cors_enabled: true
  middleware_enabled: true
  trace_to_stdout: false
  show_request_details: false
  shutdown_timeout: 30
  otel_timeout:
    enable: true
    timeout: 10
    initial_interval: 1
    max_interval: 30
    max_elapsed_time: 120
  request_timeouts:
    read_header_timeout_secs: 10
    read_timeout_secs: 120
    write_timeout_secs: 120
    idle_timeout_secs: 120
  tls:
    enabled: false
    cert_file: "/etc/minimal/cert.pem"
    key_file: "/etc/minimal/key.pem"
    min_version: "1.3"         # allowed: "1.2", "1.3"
    max_version: "1.3"
    prefer_server_ciphers: true
    cipher_suites:
      - "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384"
      - "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"
      - "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305"
      - "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
    curve_preferences:
      - "X25519"
      - "P256"
    mtls:
      enabled: false
      client_ca_file: "ca-bundle.pem"
      require_and_verify: true
definition_store:
  type: postgres
  port: "5432"
  username: minimalist
  password_source: file
  password: '__DB_PW__'
  host: postgres
  schema: minimal
  ssl_mode: ""
  connect_timeout_secs: 30
  idle_timeout_secs: 600
  max_open_connections: 20
  max_idle_connections: 25
  default_query_timeout_secs: 60
  mode: single
  encryption_key_source: env
  encryption_key: ''
max_body_bytes: 4194304
script_steps:
  max_value_depth: 32
  max_execution_time_ms: 1000
  max_value_bytes: 1048576
  max_pattern_length: 256
  max_concurrent: 64
  max_queue_wait_ms: 1000
  max_concurrent_per_org_pct: 50
  reserve_for_idle_orgs_pct: 10
cache_settings:
  ttl_seconds: 1800
  permission_refresh_secs: 300
  fold_table_names: true
  __internal__enable_license: false
auto_api:
  avg_columns_per_table: 20
  indexing_page_size: 100
  max_rows_per_page: 100
  max_page_offset: 10000000
access_token:
  max_per_user: 50
  default_expiry_days: 0
  retain_dead_days: 30
  sweep_interval_secs: 86400
agent_identity:
  mcp_prefix: ""            # empty: user ids need no prefix
  m2m_prefix: "m2m:"
  allow_no_prefix: true     # required with an empty prefix: every access token is then admitted on the MCP port
relay_server:
  url: http://relay:3099
  slug: __SLUG__
  tls_version: v1.3
  retry_count: 10
  timeout_secs: 10
  license_file: /license/license.json
  custom_tls:
    enabled: false
    cert_file: /etc/minimal/internal-ca.crt
    tls_version: v1.2
mcp:
  enabled: true
  service:
    name: minimal-mcp
    host: "0.0.0.0"          # in a container; the compose file decides who can reach it
    port: "3046"
  behind_reverse_proxy: false
