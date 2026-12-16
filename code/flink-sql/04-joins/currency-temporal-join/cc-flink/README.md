# FX Temporal Join on Confluent Cloud

## Goal

Enrich trades with the FX rate that was active at trade time using `FOR SYSTEM_TIME AS OF`, and compute the converted amount.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the study layout migration. The folder also contains a tracked SSH key pair (`ed255219`, `ed255219.pub`) unrelated to this study; if the private key was ever used, rotate it, then remove both files.

## Implementation approach

- `ddl.fx_rates.sql`: versioned reference table, append changelog, key `(from_currency, to_currency)` without the version column.
- `ddl.trades.sql`: probe-side append log. `ddl.converted_trades.sql`: sink.
- `dml.insert_fx_rates.sql` and `dml.insert_trades.sql`: seed data (9 trades, several rate ticks).
- `dml.convert_trades.sql`: `INNER JOIN fx_rates FOR SYSTEM_TIME AS OF t.trade_ts` with `STATE_TTL` of 7 days on trades, `converted_amount = notional_amount * rate`.
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline`; statement names start with `ctj-`. Deployed through the shared tools.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/currency-temporal-join/cc-flink

make sync
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM converted_trades;
```

Compare with the table in [../README.md](../README.md#expected-results): for example `TRD-001` (EUR to USD, 100000 at 09:15) must show `fx_rate = 1.085` and `converted_amount = 108500.0000`. An empty result usually means the primary key includes `valid_from` (see the pitfalls in the study README) or the watermark has not advanced.
