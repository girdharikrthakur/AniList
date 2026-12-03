import json
import logging
import time
from typing import Dict, Optional
import boto3
from botocore.config import Config
from botocore.exceptions import ClientError, EndpointConnectionError

from app.services.storage.base import BaseStorageProvider, StorageTestResult

logger = logging.getLogger(__name__)


class S3StorageProvider(BaseStorageProvider):
    """
    S3-compatible storage provider supporting Cloudflare R2, AWS S3,
    MinIO, Wasabi, and DigitalOcean Spaces.
    """

    def __init__(
        self,
        *,
        bucket_name: str,
        account_id: Optional[str] = None,
        endpoint_url: Optional[str] = None,
        access_key_id: Optional[str] = None,
        secret_access_key: Optional[str] = None,
        public_base_url: Optional[str] = None,
        region: Optional[str] = "auto",
        provider_name: str = "r2",
    ):
        self.bucket_name = (bucket_name or "").strip()
        self.account_id = (account_id or "").strip()
        self.access_key_id = (access_key_id or "").strip()
        self.secret_access_key = (secret_access_key or "").strip()
        self.public_base_url = (public_base_url or "").strip().rstrip("/")
        self.region = (region or "auto").strip()
        self.provider_name = provider_name.lower()

        # Resolve endpoint URL for Cloudflare R2 vs generic S3
        if endpoint_url and endpoint_url.strip():
            self.endpoint_url = endpoint_url.strip()
        elif self.account_id:
            self.endpoint_url = f"https://{self.account_id}.r2.cloudflarestorage.com"
        else:
            self.endpoint_url = None

        # Build boto3 client configuration
        self._s3_config = Config(
            signature_version="s3v4",
            retries={"max_attempts": 2, "mode": "standard"},
            connect_timeout=6,
            read_timeout=15,
        )

    def _get_client(self):
        return boto3.client(
            service_name="s3",
            endpoint_url=self.endpoint_url,
            aws_access_key_id=self.access_key_id,
            aws_secret_access_key=self.secret_access_key,
            region_name=self.region or "auto",
            config=self._s3_config,
        )

    def upload_bytes(
        self,
        key: str,
        data: bytes,
        content_type: str = "image/jpeg",
        cache_control: str = "public, max-age=31536000, immutable",
    ) -> str:
        s3 = self._get_client()
        clean_key = key.lstrip("/")
        s3.put_object(
            Bucket=self.bucket_name,
            Key=clean_key,
            Body=data,
            ContentType=content_type,
            CacheControl=cache_control,
        )
        return self.get_public_url(clean_key)

    def download_bytes(self, key: str) -> Optional[bytes]:
        s3 = self._get_client()
        try:
            resp = s3.get_object(Bucket=self.bucket_name, Key=key.lstrip("/"))
            return resp["Body"].read()
        except ClientError as e:
            if e.response.get("Error", {}).get("Code") in ("NoSuchKey", "404"):
                return None
            raise

    def head_object(self, key: str) -> Optional[dict]:
        s3 = self._get_client()
        try:
            resp = s3.head_object(Bucket=self.bucket_name, Key=key.lstrip("/"))
            return {
                "content_length": resp.get("ContentLength"),
                "content_type": resp.get("ContentType"),
                "etag": resp.get("ETag"),
                "last_modified": resp.get("LastModified"),
            }
        except ClientError as e:
            code = str(e.response.get("Error", {}).get("Code", ""))
            if code in ("404", "NoSuchKey", "NotFound"):
                return None
            raise

    def delete_object(self, key: str) -> bool:
        s3 = self._get_client()
        try:
            s3.delete_object(Bucket=self.bucket_name, Key=key.lstrip("/"))
            return True
        except ClientError:
            return False

    def get_public_url(self, key: str) -> str:
        clean_key = key.lstrip("/")
        if self.public_base_url:
            return f"{self.public_base_url}/{clean_key}"
        if self.endpoint_url:
            return f"{self.endpoint_url.rstrip('/')}/{self.bucket_name}/{clean_key}"
        return f"https://{self.bucket_name}.s3.amazonaws.com/{clean_key}"

    def test_connection(self) -> StorageTestResult:
        if not self.bucket_name:
            return StorageTestResult(
                success=False,
                message="Bucket name is required.",
                error_detail="Empty bucket_name configuration",
            )
        if not self.access_key_id or not self.secret_access_key:
            return StorageTestResult(
                success=False,
                message="Access Key ID and Secret Access Key are required.",
                error_detail="Missing S3 API credentials",
            )

        checks: Dict[str, bool] = {
            "endpoint_reachable": False,
            "bucket_accessible": False,
            "write_permission": False,
            "read_permission": False,
            "delete_permission": False,
        }
        probe_key = f".anitrack_test_probe_{int(time.time())}.json"
        probe_payload = json.dumps({"test": "anitrack_storage_probe", "time": time.time()}).encode("utf-8")
        start_time = time.perf_counter()

        try:
            s3 = self._get_client()

            # 1. Endpoint & Bucket Check (head_bucket)
            try:
                s3.head_bucket(Bucket=self.bucket_name)
                checks["endpoint_reachable"] = True
                checks["bucket_accessible"] = True
            except ClientError as e:
                checks["endpoint_reachable"] = True
                code = e.response.get("Error", {}).get("Code", "Unknown")
                msg = e.response.get("Error", {}).get("Message", str(e))
                if code in ("404", "NoSuchBucket"):
                    return StorageTestResult(
                        success=False,
                        checks=checks,
                        message=f"Bucket '{self.bucket_name}' not found. Verify bucket name in Cloudflare dashboard.",
                        error_detail=f"Code: {code}, Message: {msg}",
                    )
                if code in ("403", "AccessDenied"):
                    return StorageTestResult(
                        success=False,
                        checks=checks,
                        message="Access denied. Check if API token has Read & Write permissions on this bucket.",
                        error_detail=f"Code: {code}, Message: {msg}",
                    )
                raise

            # 2. Write Probe (put_object)
            s3.put_object(
                Bucket=self.bucket_name,
                Key=probe_key,
                Body=probe_payload,
                ContentType="application/json",
            )
            checks["write_permission"] = True

            # 3. Read Probe (get_object)
            resp = s3.get_object(Bucket=self.bucket_name, Key=probe_key)
            read_bytes = resp["Body"].read()
            if read_bytes == probe_payload:
                checks["read_permission"] = True

            # 4. Delete Probe (delete_object)
            s3.delete_object(Bucket=self.bucket_name, Key=probe_key)
            checks["delete_permission"] = True

            latency_ms = int((time.perf_counter() - start_time) * 1000)
            return StorageTestResult(
                success=True,
                latency_ms=latency_ms,
                checks=checks,
                message=f"All diagnostic checks passed successfully ({latency_ms}ms round-trip latency).",
            )

        except EndpointConnectionError as e:
            logger.error(f"S3 endpoint connection error: {e}")
            return StorageTestResult(
                success=False,
                checks=checks,
                message="Could not connect to S3 storage endpoint. Verify endpoint URL or network access.",
                error_detail="Endpoint connection unreachable or timed out.",
            )
        except ClientError as e:
            logger.warning(f"S3 client error: {e}")
            latency_ms = int((time.perf_counter() - start_time) * 1000)
            code = e.response.get("Error", {}).get("Code", "Unknown")
            if code in ("InvalidAccessKeyId", "SignatureDoesNotMatch"):
                friendly_msg = "Invalid S3 credentials. Verify Access Key ID and Secret Access Key."
            elif code in ("403", "AccessDenied"):
                friendly_msg = "API Token lacks required permissions (need Object Read & Write)."
            else:
                friendly_msg = f"Storage API error: {code}"

            return StorageTestResult(
                success=False,
                latency_ms=latency_ms,
                checks=checks,
                message=friendly_msg,
                error_detail=f"S3 ClientError ({code})",
            )
        except Exception as e:
            logger.error(f"S3 probe unexpected error: {e}", exc_info=True)
            latency_ms = int((time.perf_counter() - start_time) * 1000)
            return StorageTestResult(
                success=False,
                latency_ms=latency_ms,
                checks=checks,
                message="Unexpected error during S3 connection test.",
                error_detail="Storage test operation failed. Check server logs.",
            )
        finally:
            # Ensure probe file cleanup attempt
            if checks["write_permission"] and not checks["delete_permission"]:
                try:
                    s3.delete_object(Bucket=self.bucket_name, Key=probe_key)
                except Exception:
                    pass
