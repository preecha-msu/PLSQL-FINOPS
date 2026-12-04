SET DEFINE OFF
CREATE TABLE plsql_finops_telemetry_log (
    run_id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    module_code       VARCHAR2(16),
    cache_mode        VARCHAR2(10),
    scale_gb          NUMBER,
    rows_processed    NUMBER,
    elapsed_sec       NUMBER(12,4),
    cpu_sec           NUMBER(12,4),
    pga_max_mb        NUMBER(12,2),
    logical_gets      NUMBER,
    physical_reads    NUMBER,
    captured_at       TIMESTAMP DEFAULT SYSTIMESTAMP
);