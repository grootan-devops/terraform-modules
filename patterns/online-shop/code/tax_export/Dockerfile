# Build it from the folder code/: docker build --platform linux/arm64 -f tax_export/Dockerfile .
FROM public.ecr.aws/docker/library/python:3.14-slim
WORKDIR /app
RUN pip install --no-cache-dir boto3 pg8000==1.31.8
ADD https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem rds-certificates.pem
COPY functions/common/database.py tax_export/export.py ./
RUN chmod 644 *.pem && useradd --uid 1000 app
USER 1000
CMD ["python", "export.py"]
