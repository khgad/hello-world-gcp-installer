import logging
import os
from functools import lru_cache

from fastapi import Depends, FastAPI, HTTPException
from google.api_core.exceptions import GoogleAPIError
from google.api_core.retry import Retry
from google.cloud import firestore

COLLECTION = "messages"
DOCUMENT = "hello"
TIMEOUT_SECONDS = 5

logger = logging.getLogger("uvicorn.error")
app = FastAPI(title="Hello API")


@lru_cache
def get_db() -> firestore.Client:
    return firestore.Client(database=os.getenv("FIRESTORE_DATABASE", "(default)"))


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/api/message")
def read_message(db: firestore.Client = Depends(get_db)):
    try:
        snapshot = (
            db.collection(COLLECTION)
            .document(DOCUMENT)
            .get(retry=Retry(timeout=TIMEOUT_SECONDS), timeout=TIMEOUT_SECONDS)
        )
    except GoogleAPIError as error:
        logger.error("Database read failed: %s", error)
        raise HTTPException(status_code=503, detail="Database unavailable")

    message = (snapshot.to_dict() or {}).get("text")
    if not message:
        logger.error("No text in document %s/%s", COLLECTION, DOCUMENT)
        raise HTTPException(status_code=404, detail="Message not found")
    return {"message": message}
