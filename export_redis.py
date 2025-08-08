import redis
import json
import logging
from google.cloud import storage

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[logging.FileHandler('redis_export.log'), logging.StreamHandler()]
)
logger = logging.getLogger(__name__)

# Configuration
REDIS_HOST = "x.x.x.x"  # VM has direct access
REDIS_PORT = 6379
REDIS_DB = 0
OUTPUT_FILE = "redis_export.json"
GCS_BUCKET = "redis-backup-prj-hg-apps-prod"
GCS_OBJECT = "redis_export_20250710.json"

def export_redis_keys():
    try:
        logger.info("Connecting to Redis")
        client = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, db=REDIS_DB, decode_responses=True)

        data = {}
        key_count = 0
        cursor = 0
        while True:
            cursor, keys = client.scan(cursor=cursor, count=1000)
            for key in keys:
                key_type = client.type(key)
                if key_type == "none":
                    logger.warning(f"Skipping key {key} with type 'none' (may be deleted or invalid)")
                    continue
                if key_type == "string":
                    data[key] = client.get(key)
                elif key_type == "hash":
                    data[key] = client.hgetall(key)
                elif key_type == "list":
                    data[key] = client.lrange(key, 0, -1)
                elif key_type == "set":
                    data[key] = list(client.smembers(key))
                elif key_type == "zset":
                    data[key] = {v[0]: v[1] for v in client.zrange(key, 0, -1, withscores=True)}
                else:
                    logger.warning(f"Skipping unsupported key type {key_type} for {key}")
                    data[key] = None
                key_count += 1
            if cursor == 0:
                break
        logger.info(f"Exported {key_count} keys")

        logger.info(f"Saving to {OUTPUT_FILE}")
        with open(OUTPUT_FILE, 'w') as f:
            json.dump(data, f, indent=2)

        logger.info(f"Uploading to gs://{GCS_BUCKET}/{GCS_OBJECT}")
        storage_client = storage.Client()
        bucket = storage_client.bucket(GCS_BUCKET)
        blob = bucket.blob(GCS_OBJECT)
        blob.upload_from_filename(OUTPUT_FILE)
        logger.info("Upload complete")

    except redis.RedisError as e:
        logger.error(f"Redis error: {e}")
        raise
    except Exception as e:
        logger.error(f"Error: {e}")
        raise
    finally:
        client.close()
        logger.info("Redis connection closed")

if __name__ == "__main__":
    logger.info("Starting export")
    export_redis_keys()
    logger.info("Export complete")
