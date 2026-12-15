FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-jpn tesseract-ocr-jpn-vert tesseract-ocr-chi-sim tesseract-ocr-chi-sim-vert tesseract-ocr-eng && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY server.py .
CMD ["python", "server.py"]
