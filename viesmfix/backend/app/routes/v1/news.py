from fastapi import APIRouter, Query, HTTPException
from typing import Optional
import os
import httpx
from datetime import datetime, timedelta

router = APIRouter(prefix="/news", tags=["news"])

@router.get("/top-headlines")
async def get_top_headlines(
    category: Optional[str] = None,
    country: Optional[str] = "us",
    page: int = 1,
    page_size: int = Query(20, alias="pageSize")
):
    news_api_key = os.getenv("NEWS_API_KEY")
    
    if news_api_key and news_api_key != "your_news_api_key_here":
        try:
            async with httpx.AsyncClient() as client:
                params = {
                    "apiKey": news_api_key,
                    "country": country,
                    "page": page,
                    "pageSize": page_size
                }
                if category:
                    params["category"] = category
                
                response = await client.get(
                    "https://newsapi.org/v2/top-headlines",
                    params=params,
                    timeout=10.0
                )
                response.raise_for_status()
                return response.json()
        except Exception as e:
            # Fallback to mock on error
            pass
            
    # Mock fallback
    return {
        "status": "ok",
        "articles": [
            {
                "source": {"id": "1", "name": "TechCrunch"},
                "author": "John Doe",
                "title": "The Future of AI in Streaming Services is Here",
                "description": "How artificial intelligence is reshaping content delivery.",
                "url": "https://example.com/news/1",
                "urlToImage": "https://images.unsplash.com/photo-1485827404703-89b55fcc595e?ixlib=rb-4.0.3&auto=format&fit=crop&w=1200&q=80",
                "publishedAt": datetime.utcnow().isoformat() + "Z",
                "content": "AI is changing everything..."
            },
            {
                "source": {"id": "2", "name": "The Verge"},
                "author": "Jane Smith",
                "title": "Global Sports Events See Record Digital Viewership",
                "description": "Streaming platforms report unprecedented concurrent users during finals.",
                "url": "https://example.com/news/2",
                "urlToImage": "https://images.unsplash.com/photo-1540747913346-19e32dc3e97e?ixlib=rb-4.0.3&auto=format&fit=crop&w=1200&q=80",
                "publishedAt": (datetime.utcnow() - timedelta(hours=2)).isoformat() + "Z",
                "content": "Millions tuned in..."
            },
            {
                "source": {"id": "3", "name": "Variety"},
                "author": "Mike Johnson",
                "title": "New Fall TV Lineup Announced",
                "description": "What to watch this autumn on major streaming platforms.",
                "url": "https://example.com/news/3",
                "urlToImage": "https://images.unsplash.com/photo-1522869635100-9f4c5e86aa37?ixlib=rb-4.0.3&auto=format&fit=crop&w=1200&q=80",
                "publishedAt": (datetime.utcnow() - timedelta(hours=5)).isoformat() + "Z",
                "content": "The networks have unveiled..."
            }
        ]
    }
