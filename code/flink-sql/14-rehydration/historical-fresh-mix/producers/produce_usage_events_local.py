#!/usr/bin/env python3
"""
Produce a continuous stream of SaaS usage events as plain JSON (no Schema Registry) and keep a
ledger of what Kafka acknowledged, for the oss-flink Flavor of historical-fresh-mix.

Broker and auth come from environment variables (KAFKA_BOOTSTRAP_SERVERS, KAFKA_API_KEY, ...),
see cm_py_lib/config.py. Runs until --count events are sent, or SIGTERM/SIGINT; then writes the
ledger: events, sum of usage_count, and the last acknowledged offset per partition.

Usage::

    KAFKA_BOOTSTRAP_SERVERS=localhost:9092 KAFKA_REPLICATION_FACTOR=1 KAFKA_PARTITIONS=3 \
        uv run produce_usage_events_local.py --ledger ledger.json
"""

from __future__ import annotations

import argparse
import json
import random
import signal
import sys
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path

from pydantic import BaseModel, Field


def _flink_sql_root() -> Path:
    for parent in Path(__file__).resolve().parents:
        if (parent / "code" / "flink-sql" / "cm_py_lib" / "kafka_json_producer.py").is_file():
            return parent / "code" / "flink-sql"
    raise RuntimeError("Could not find code/flink-sql/cm_py_lib. Run from the flink-studies repo.")


sys.path.insert(0, str(_flink_sql_root()))
from cm_py_lib.kafka_json_producer import KafkaJSONProducer  # noqa: E402

USERS = tuple(f"user_{i:03d}" for i in range(1, 11))
PRODUCTS = ("analytics-pro", "workflow-hub")
FEATURES = ("api-calls", "exports", "dashboards")


class UsageEvent(BaseModel):
    key: str
    product_id: str
    feature_id: str
    event_id: str
    usage_count: int = Field(ge=1)
    event_time: str


class LedgerProducer(KafkaJSONProducer):
    """Records only the events Kafka acknowledged."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.events = 0
        self.total_usage = 0
        self.last_offsets: dict[int, int] = {}
        self.pending_usage = 0

    def _delivery_report(self, err, msg):
        if err is not None:
            print(f"Message delivery failed: {err}")
            return
        self.events += 1
        self.total_usage += self.pending_usage
        self.last_offsets[msg.partition()] = max(self.last_offsets.get(msg.partition(), -1), msg.offset())


def main() -> None:
    parser = argparse.ArgumentParser(description="Produce usage events with an acknowledged-events ledger")
    parser.add_argument("--topic", default="usage_events")
    parser.add_argument("--count", type=int, default=0, help="0 = run until SIGTERM/SIGINT")
    parser.add_argument("--interval", type=float, default=0.1, help="seconds between events")
    parser.add_argument("--ledger", default="ledger.json")
    args = parser.parse_args()

    stop = False

    def _stop(*_):
        nonlocal stop
        stop = True

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    producer = LedgerProducer(topic_name=args.topic, use_schema_registry=False, model_class=UsageEvent)
    sent = 0
    while not stop and (args.count == 0 or sent < args.count):
        event = UsageEvent(
            key=random.choice(USERS),
            product_id=random.choice(PRODUCTS),
            feature_id=random.choice(FEATURES),
            event_id=uuid.uuid4().hex,
            usage_count=random.randint(1, 5),
            event_time=datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3],
        )
        producer.pending_usage = event.usage_count
        # send_record flushes, so the delivery callback has run when it returns.
        if not producer.send_record(event.key, event):
            break
        sent += 1
        time.sleep(args.interval)

    producer.flush_and_close()
    Path(args.ledger).write_text(
        json.dumps(
            {"events": producer.events, "total_usage": producer.total_usage,
             "last_offsets": {str(p): o for p, o in sorted(producer.last_offsets.items())}},
            indent=2,
        )
    )
    print(f"ledger written to {args.ledger}: {producer.events} events, total_usage={producer.total_usage}")


if __name__ == "__main__":
    main()
