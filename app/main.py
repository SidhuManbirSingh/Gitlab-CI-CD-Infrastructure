import time
from typing import Dict, List

from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from pydantic import BaseModel

app = FastAPI(
    title="Sample Microservice API",
    description="Lightweight FastAPI service deployed via GitLab CI/CD and monitored by Prometheus.",
    version="1.0.0",
)

HTTP_REQUESTS_TOTAL = Counter(
    "http_requests_total",
    "Total number of HTTP requests handled by the sample API",
    ["method", "path", "status"],
)

HTTP_REQUEST_DURATION_SECONDS = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
)


class ItemCreate(BaseModel):
    name: str
    description: str = ""


class Item(ItemCreate):
    id: int


_items: List[Item] = [
    Item(id=1, name="gitlab-ce", description="Self-hosted Git and CI/CD server"),
    Item(id=2, name="gitlab-runner", description="Kubernetes executor for pipeline jobs"),
]


@app.middleware("http")
async def track_prometheus_metrics(request: Request, call_next):
    start_time = time.perf_counter()
    response = await call_next(request)
    duration = time.perf_counter() - start_time
    path = request.url.path

    HTTP_REQUESTS_TOTAL.labels(
        method=request.method,
        path=path,
        status=str(response.status_code),
    ).inc()
    HTTP_REQUEST_DURATION_SECONDS.labels(method=request.method, path=path).observe(duration)
    return response


@app.get("/")
def read_root() -> Dict[str, str]:
    return {"service": "sample-api", "version": "1.0.0", "status": "running"}


@app.get("/health")
def health_check() -> Dict[str, str]:
    return {"status": "ok"}


@app.get("/metrics")
def metrics() -> Response:
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/api/items", response_model=List[Item])
def list_items() -> List[Item]:
    return _items


@app.post("/api/items", response_model=Item, status_code=201)
def create_item(payload: ItemCreate) -> Item:
    new_item = Item(
        id=len(_items) + 1,
        name=payload.name,
        description=payload.description,
    )
    _items.append(new_item)
    return new_item
