from flask import Flask

app = Flask(__name__)


@app.get("/health")
def health():
    return {"status": "UP"}


@app.get("/")
def hello():
    return "Hello from Flask"
