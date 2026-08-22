import logging
import json
from datetime import datetime, timezone

class StructuredLogger(logging.Formatter):
    """
    Phase 10: Centralized Structured Logging for ELK/Datadog integration.
    Formats logs as JSON containing Trace ID, User ID, and Environment tags.
    """
    def format(self, record):
        log_obj = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
            "environment": "production" # Can be injected via env vars
        }
        
        if hasattr(record, "trace_id"):
            log_obj["trace_id"] = record.trace_id
        if hasattr(record, "user_id"):
            log_obj["user_id"] = record.user_id
            
        if record.exc_info:
            log_obj["exception"] = self.formatException(record.exc_info)
            
        return json.dumps(log_obj)

def setup_logging():
    logger = logging.getLogger()
    logger.setLevel(logging.INFO)
    
    handler = logging.StreamHandler()
    handler.setFormatter(StructuredLogger())
    
    # Remove existing handlers to prevent duplicates
    if logger.hasHandlers():
        logger.handlers.clear()
        
    logger.addHandler(handler)
    
    return logger
