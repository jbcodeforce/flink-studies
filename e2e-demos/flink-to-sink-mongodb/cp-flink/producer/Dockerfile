# Order generator image. UBI minimal Python base (Red Hat registry), non-root (uid 1001).
FROM registry.access.redhat.com/ubi9/python-312-minimal:latest

WORKDIR /opt/app-root/src

# uv resolves from the lock file; confluent-kafka ships a manylinux wheel with librdkafka bundled.
COPY --chown=1001:0 pyproject.toml uv.lock ./
RUN pip install --no-cache-dir uv \
 && uv sync --frozen --no-dev --no-install-project

COPY --chown=1001:0 producer.py ./

USER 1001
ENV PATH="/opt/app-root/src/.venv/bin:${PATH}" PYTHONUNBUFFERED=1
CMD ["python", "producer.py"]
