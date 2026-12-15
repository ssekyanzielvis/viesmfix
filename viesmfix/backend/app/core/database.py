import asyncio
from typing import AsyncGenerator
from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine, async_sessionmaker
from sqlalchemy.orm import declarative_base
from app.core.config import settings

Base = declarative_base()

# Create async engine for Supabase PostgreSQL with pre-ping, recycling, and timeouts
engine = create_async_engine(
    settings.DATABASE_URL.replace("postgresql://", "postgresql+asyncpg://"),
    echo=False,
    pool_pre_ping=True,
    pool_recycle=180,
    pool_size=10,
    max_overflow=20,
    connect_args={
        "timeout": 25.0,
        "command_timeout": 25.0,
    },
)

# Async session maker
async_session = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autocommit=False,
    autoflush=False
)

async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """Dependency injection session generator with fast teardown bounds"""
    session = async_session()
    try:
        yield session
    except Exception:
        try:
            await asyncio.wait_for(session.rollback(), timeout=1.5)
        except Exception:
            pass
        raise
    finally:
        try:
            await asyncio.wait_for(session.close(), timeout=1.5)
        except Exception:
            pass
