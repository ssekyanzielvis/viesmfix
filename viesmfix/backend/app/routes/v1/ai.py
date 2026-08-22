from fastapi import APIRouter, Depends, HTTPException, Body
from app.core.security import get_current_user
from app.services.ai_service import AIService

router = APIRouter()

# ── Content Intelligence ──

@router.post("/keywords")
async def get_keywords(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    title = payload.get("title", "")
    overview = payload.get("overview", "")
    keywords = await AIService.generate_keywords(title, overview)
    return {"keywords": keywords}

@router.post("/auto-tag")
async def auto_tag_content(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    title = payload.get("title", "")
    overview = payload.get("overview", "")
    keywords = await AIService.generate_keywords(title, overview)
    
    # Simulate AI category suggestion
    suggested_categories = []
    text_to_analyze = (title + " " + overview).lower()
    if "action" in text_to_analyze or "fight" in text_to_analyze:
        suggested_categories.append("Action Movies")
    if "love" in text_to_analyze or "romance" in text_to_analyze:
        suggested_categories.append("Romance")
    if "korea" in text_to_analyze or "seoul" in text_to_analyze:
        suggested_categories.append("Korean Series")
    if "documentary" in text_to_analyze or "history" in text_to_analyze:
        suggested_categories.append("Documentaries")
        
    if not suggested_categories:
        suggested_categories = ["Recommended For You", "New Releases"]
        
    return {
        "tags": keywords,
        "suggested_categories": suggested_categories
    }

@router.get("/similar/{movie_id}")
async def get_similar(movie_id: int, user: dict = Depends(get_current_user)):
    movies = await AIService.get_similar_movies(movie_id)
    return {"similar_movie_ids": movies}

# ── Audio & Subtitles ──

@router.post("/transcribe")
async def transcribe_audio(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    audio_uri = payload.get("audio_uri", "")
    srt = await AIService.generate_subtitles(audio_uri)
    return {"srt_content": srt}

# ── Community Safety (Moderation) ──

@router.post("/moderate")
async def moderate_content(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    text = payload.get("text", "")
    is_spam = await AIService.detect_spam_comment(text)
    is_toxic = await AIService.detect_toxic_content(text)
    return {
        "spam": is_spam,
        "toxic": is_toxic,
        "safe": not is_spam and not is_toxic
    }

@router.post("/analyze-account")
async def analyze_account(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    risk_score = await AIService.detect_fake_account(payload)
    return {"bot_probability": risk_score}

# ── Predictive Analytics ──

@router.get("/personalize/homepage")
async def personalize_homepage(user: dict = Depends(get_current_user)):
    user_id = user.get("sub")
    page_data = await AIService.generate_personalized_homepage(user_id)
    return page_data

@router.get("/predict/trending")
async def predict_trending(user: dict = Depends(get_current_user)):
    # In reality, fetch recent metrics from DB here
    trending = await AIService.predict_trending_content([])
    return {"forecast": trending}

@router.get("/predict/churn/{target_user_id}")
async def predict_churn(target_user_id: str, user: dict = Depends(get_current_user)):
    prob = await AIService.predict_churn(target_user_id)
    return {"churn_probability": prob}
