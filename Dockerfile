FROM python:3.12-slim

WORKDIR /app

COPY server/requirements.txt ./server/requirements.txt
RUN pip install --no-cache-dir -r server/requirements.txt

COPY server/ ./server/
COPY export/web/ ./export/web/

ENV PORT=8000
EXPOSE 8000

CMD ["python", "server/server.py"]
