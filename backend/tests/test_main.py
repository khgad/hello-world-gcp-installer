from unittest.mock import MagicMock

import pytest
from fastapi.testclient import TestClient
from google.api_core.exceptions import PermissionDenied, ServiceUnavailable

from main import app, get_db

client = TestClient(app)


@pytest.fixture
def read():
    db = MagicMock()
    app.dependency_overrides[get_db] = lambda: db
    yield db.collection.return_value.document.return_value.get
    app.dependency_overrides.clear()


def test_returns_the_stored_message(read):
    read.return_value.to_dict.return_value = {"text": "From the database"}
    response = client.get("/api/message")
    assert response.status_code == 200
    assert response.json() == {"message": "From the database"}


@pytest.mark.parametrize("stored", [None, {}, {"text": ""}])
def test_missing_message_is_an_error(read, stored):
    read.return_value.to_dict.return_value = stored
    assert client.get("/api/message").status_code == 404


@pytest.mark.parametrize("error", [ServiceUnavailable("down"), PermissionDenied("no")])
def test_database_failure_is_an_error(read, error):
    read.side_effect = error
    response = client.get("/api/message")
    assert response.status_code == 503
    assert response.json() == {"detail": "Database unavailable"}


def test_health_does_not_need_the_database():
    assert client.get("/health").status_code == 200
