service:
  name: Relay Server
  host: "0.0.0.0"
  port: "3099"
  version: "0.0.1"
  environment: "development"
  server_key: "__RELAY_KEY__"
  log_level: "debug"
  debug_mode: true
  otel_endpoint: "localhost:4317"
  strict_local_host: false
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
license_server:
  url: https://relay.license.littlebitlabs.com
  slug: __SLUG__
  tls_version: v1.3
  retry_count: 10
  license_file: /license/license.json
custom_tls:
  enabled: false
  cert_file: /etc/minimal/internal-ca.crt
  tls_version: v1.2
  timeout_secs: 10
  retry_count: 10
