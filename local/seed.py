import os
import sys

from google.cloud import firestore

if not os.getenv("FIRESTORE_EMULATOR_HOST"):
    sys.exit("FIRESTORE_EMULATOR_HOST is not set. This script is for local use only.")

text = sys.argv[1] if len(sys.argv) > 1 else "Hello world"
db = firestore.Client(database=os.getenv("FIRESTORE_DATABASE", "(default)"))
db.collection("messages").document("hello").set({"text": text})
print(f"Saved message: {text}")
