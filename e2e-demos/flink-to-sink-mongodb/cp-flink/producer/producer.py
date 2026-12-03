"""Order generator: writes JSON orders to a Kafka topic at a controlled rate.

Order shape (same as the oss-flink datagen table):
  order_id    BIGINT  sequential, starting at ORDER_ID_START
  customer_id INT     1..NUM_CUSTOMERS, also the Kafka message key
  amount      DOUBLE  10..500, 2 decimals
  order_ts    BIGINT  epoch milliseconds (UTC) at generation time

Settings come from environment variables (see below). The run ends when COUNT messages have been
produced or DURATION_SECONDS have elapsed, whichever comes first, or on SIGTERM/SIGINT.
"""

import json
import os
import random
import signal
import sys
import time

from confluent_kafka import KafkaException, Producer


def env_int(name: str, default: int) -> int:
    return int(os.environ.get(name, default))


BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP_SERVERS", "kafka.confluent.svc.cluster.local:9071")
TOPIC = os.environ.get("TOPIC", "orders")
RATE = env_int("RATE", 1000)  # messages per second, 0 = as fast as possible
COUNT = env_int("COUNT", 100000)  # total messages, 0 = no limit
DURATION_SECONDS = env_int("DURATION_SECONDS", 0)  # 0 = no limit
NUM_CUSTOMERS = env_int("NUM_CUSTOMERS", 10)
ORDER_ID_START = env_int("ORDER_ID_START", 1)
LINGER_MS = env_int("LINGER_MS", 20)
BATCH_NUM_MESSAGES = env_int("BATCH_NUM_MESSAGES", 10000)
REPORT_INTERVAL_SECONDS = env_int("REPORT_INTERVAL_SECONDS", 5)

stats = {"delivered": 0, "failed": 0}
stop = False


def on_delivery(err, _msg) -> None:
    if err is not None:
        stats["failed"] += 1
        if stats["failed"] <= 5:
            print(f"delivery failed: {err}", file=sys.stderr, flush=True)
    else:
        stats["delivered"] += 1


def request_stop(_signum, _frame) -> None:
    global stop
    stop = True


def main() -> int:
    signal.signal(signal.SIGTERM, request_stop)
    signal.signal(signal.SIGINT, request_stop)

    producer = Producer(
        {
            "bootstrap.servers": BOOTSTRAP,
            "linger.ms": LINGER_MS,
            "batch.num.messages": BATCH_NUM_MESSAGES,
            "compression.type": "lz4",
            "acks": "all",
            "enable.idempotence": True,
        }
    )

    print(
        f"producing to topic={TOPIC} bootstrap={BOOTSTRAP} rate={RATE or 'unlimited'}/s "
        f"count={COUNT or 'unlimited'} duration={f'{DURATION_SECONDS}s' if DURATION_SECONDS else 'unlimited'} "
        f"customers={NUM_CUSTOMERS}",
        flush=True,
    )

    start = time.monotonic()
    last_report = start
    last_report_sent = 0
    sent = 0

    while not stop:
        elapsed = time.monotonic() - start
        if COUNT and sent >= COUNT:
            break
        if DURATION_SECONDS and elapsed >= DURATION_SECONDS:
            break

        # Schedule-based pacing: how many messages should exist by now, produce the gap in one burst.
        if RATE:
            target = int(elapsed * RATE) + 1
            if sent >= target:
                time.sleep(min(0.005, (sent - target + 1) / RATE))
                producer.poll(0)
                continue
            burst = target - sent
        else:
            burst = 1000
        if COUNT:
            burst = min(burst, COUNT - sent)

        for _ in range(burst):
            customer_id = random.randint(1, NUM_CUSTOMERS)
            order = {
                "order_id": ORDER_ID_START + sent,
                "customer_id": customer_id,
                "amount": round(random.uniform(10, 500), 2),
                "order_ts": int(time.time() * 1000),
            }
            while True:
                try:
                    producer.produce(
                        TOPIC,
                        key=str(customer_id).encode(),
                        value=json.dumps(order).encode(),
                        on_delivery=on_delivery,
                    )
                    break
                except BufferError:
                    producer.poll(0.1)  # local queue full: let delivery reports drain it
                except KafkaException as exc:
                    print(f"produce error: {exc}", file=sys.stderr, flush=True)
                    return 1
            sent += 1
        producer.poll(0)

        now = time.monotonic()
        if now - last_report >= REPORT_INTERVAL_SECONDS:
            print(
                f"t={now - start:6.1f}s produced={sent} delivered={stats['delivered']} "
                f"rate={(sent - last_report_sent) / (now - last_report):,.0f}/s",
                flush=True,
            )
            last_report, last_report_sent = now, sent

    producer.flush()
    elapsed = time.monotonic() - start
    print(
        f"done: produced={sent} delivered={stats['delivered']} failed={stats['failed']} "
        f"elapsed={elapsed:.2f}s achieved_rate={sent / elapsed:,.0f}/s",
        flush=True,
    )
    return 0 if stats["failed"] == 0 and stats["delivered"] == sent else 1


if __name__ == "__main__":
    sys.exit(main())
