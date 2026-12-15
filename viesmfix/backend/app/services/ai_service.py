import random
import logging
import httpx
from typing import Dict, Any, List
from app.core.config import settings


class AIService:

    logger = logging.getLogger("AIService")

    # ── Gemini helper ──────────────────────────────────────────────────────────

    @staticmethod
    async def _gemini(prompt: str, max_tokens: int = 512) -> str:
        """Calls Google Gemini Free-Tier API with automatic model failover."""
        key = settings.AI_API_KEY.strip()
        if not key or key in ("mock", "your-gemini-api-key", ""):
            return ""          # caller handles empty → mock branch

        requested = (settings.AI_MODEL_NAME or "gemini-3.1-flash-lite").strip()
        legacy_aliases = {
            "gemini-1.5-flash",
            "gemini-1.5-flash-8b",
            "gemini-2.0-flash",
            "gemini-2.5-flash",
            "gemini-2.5-flash-lite",
            "gemini-pro",
            "gemini-3.5-flash-lite",
            "gemini-3.8-flash",
        }
        primary = "gemini-3.1-flash-lite" if requested in legacy_aliases else requested
        candidates = []
        for m in (primary, "gemini-3.1-flash-lite", "gemini-flash-lite-latest", "gemini-3-flash-preview", "gemini-flash-latest"):
            if m and m not in candidates:
                candidates.append(m)

        payload = {
            "contents": [{"role": "user", "parts": [{"text": prompt}]}],
            "generationConfig": {"maxOutputTokens": max_tokens, "temperature": 0.7},
        }
        async with httpx.AsyncClient(timeout=14.0) as client:
            for model in candidates:
                url = (
                    f"https://generativelanguage.googleapis.com/v1beta/models/"
                    f"{model}:generateContent?key={key}"
                )
                try:
                    resp = await client.post(url, json=payload)
                    if resp.status_code != 200:
                        AIService.logger.warning(
                            "Gemini %s failed: status=%s body=%s",
                            model,
                            resp.status_code,
                            resp.text[:250],
                        )
                        continue
                    data = resp.json()
                    parts = data.get("candidates", [{}])[0].get("content", {}).get("parts", [])
                    text_out = "\n".join(p.get("text", "") for p in parts if p.get("text")).strip()
                    if text_out:
                        return text_out
                except Exception as error:
                    AIService.logger.warning("Gemini %s exception: %s %r", model, type(error).__name__, error)
        return ""

    # ── Content description generator (used by CMS "AI Assist" button) ────────

    @staticmethod
    async def generate_content_description(title: str, genres: str = "") -> str:
        """Generates a compelling movie/show overview for the catalog."""
        genre_hint = f" ({genres})" if genres else ""
        prompt = (
            f"Write a compelling, 2-3 sentence streaming platform description for a "
            f"movie or show titled \"{title}\"{genre_hint}. "
            f"Be concise, engaging, and avoid spoilers. "
            f"Do not include a title or heading — just the description text."
        )
        result = await AIService._gemini(prompt, max_tokens=200)
        if result:
            return result
        # Mock fallback
        return (
            f"Experience the captivating world of \"{title}\" — a story that blends "
            f"stunning visuals with a deeply human narrative. Stream it now exclusively "
            f"on ViesMFix."
        )

    # ── Movie recommendations ──────────────────────────────────────────────────

    @staticmethod
    async def generate_movie_recommendations(
        user_id: str, mood: str, history: List[int]
    ) -> List[int]:
        """AI Recommendation engine based on user mood and watch logs."""
        base = [27205, 157336, 19995, 680, 155, 13, 278, 238, 120, 121]
        filtered = [m for m in base if m not in history]
        random.shuffle(filtered)
        return filtered[:5]

    @staticmethod
    async def get_similar_movies(movie_id: int) -> List[int]:
        """Heuristic/mock matching to suggest visually/thematically similar titles."""
        # In a real scenario, this would query a vector DB (e.g. pgvector) based on embeddings
        base = [680, 155, 13, 278, 238, 120, 121]
        random.shuffle(base)
        return base[:5]

    @staticmethod
    async def generate_keywords(title: str, overview: str) -> List[str]:
        """Extracts SEO-optimized tags and genres using LLM."""
        prompt = (
            f"Generate a comma-separated list of 5 to 8 highly relevant keywords or sub-genres "
            f"for a movie titled '{title}' with the following overview: '{overview}'. "
            f"Only output the comma-separated list, nothing else."
        )
        result = await AIService._gemini(prompt, max_tokens=100)
        if result:
            return [k.strip() for k in result.split(',') if k.strip()]
        return ["action", "thriller", "drama", "trending", "must-watch"]

    @staticmethod
    async def analyze_ticket_sentiment(subject: str, message: str) -> dict:
        """Analyzes a support ticket and returns sentiment and priority."""
        prompt = (
            f"Analyze the following support ticket.\n"
            f"Subject: {subject}\n"
            f"Message: {message}\n"
            f"Provide a brief sentiment description (e.g. 'Frustrated', 'Neutral', 'Happy', 'Angry') "
            f"and assign a priority level exactly from these four options: 'Low', 'Normal', 'High', 'Urgent'.\n"
            f"Format your response as a JSON object with 'sentiment' and 'priority' keys. Do NOT output markdown code blocks, just raw JSON."
        )
        result = await AIService._gemini(prompt, max_tokens=100)
        
        # Parse JSON manually as LLMs can sometimes add markdown blocks
        import json
        import re
        
        try:
            # Strip markdown if present
            clean_result = re.sub(r'```json|```', '', result).strip()
            parsed = json.loads(clean_result)
            return {
                "sentiment": parsed.get("sentiment", "Neutral"),
                "priority": parsed.get("priority", "Normal")
            }
        except Exception:
            return {
                "sentiment": "Neutral (Fallback)",
                "priority": "Normal"
            }

    # ── Audio & NLP ────────────────────────────────────────────────────────────

    @staticmethod
    async def generate_movie_metadata(title: str, overview: str, basic_genres: str = "") -> dict:
        """Generates comprehensive movie metadata for the advanced upload workflow."""
        prompt = (
            f"Generate structured metadata for a movie titled '{title}'. "
            f"Overview: '{overview}'. "
            f"Hint genres: '{basic_genres}'. "
            f"Output exactly valid JSON matching this schema:\n"
            f"{{\n"
            f"  \"ai_summary\": \"A short, engaging 2-sentence summary\",\n"
            f"  \"themes\": [\"theme1\", \"theme2\"],\n"
            f"  \"moods\": [\"mood1\", \"mood2\"],\n"
            f"  \"scene_classifications\": [\"Violence\", \"Romance\", \"Action Sequences\"],\n"
            f"  \"movie_dna\": {{\"visual_style\": \"Dark\", \"pacing\": \"Fast\", \"target_audience\": \"Adults\"}},\n"
            f"  \"recommendation_tags\": [\"tag1\", \"tag2\"]\n"
            f"}}\n"
            f"Do not include Markdown blocks (e.g. ```json), just the raw JSON text."
        )
        
        result = await AIService._gemini(prompt, max_tokens=500)
        
        if result:
            try:
                import json
                # Remove backticks if present
                clean_json = result.replace("```json", "").replace("```", "").strip()
                parsed = json.loads(clean_json)
                parsed["_source"] = "gemini"
                return parsed
            except Exception as e:
                print(f"Failed to parse AI JSON: {e}")
        
        # Mock fallback
        return {
            "ai_summary": f"Experience the magic of {title}, an unforgettable journey.",
            "themes": ["Hero's Journey", "Good vs Evil"],
            "moods": ["Epic", "Emotional"],
            "scene_classifications": ["Action Sequences", "Mild Language"],
            "movie_dna": {"visual_style": "Cinematic", "pacing": "Moderate", "target_audience": "General"},
            "recommendation_tags": ["Blockbuster", "Award Winning", "Must Watch"],
            "_source": "fallback",
        }

    @staticmethod
    async def generate_subtitles(audio_uri: str) -> str:
        """Mocks a Whisper Speech-to-Text pipeline returning an SRT payload."""
        return (
            "1\n00:00:01,000 --> 00:00:04,000\n[Music Playing]\n\n"
            "2\n00:00:05,000 --> 00:00:08,000\nWelcome to ViesMFix AI Auto-Captioning.\n"
        )

    @staticmethod
    async def generate_subtitles_translation(srt_content: str, target_lang: str) -> str:
        """Translates subtitle caption tracks (SRT format) to the target language."""
        prompt = (
            f"Translate the following SRT subtitle content to {target_lang}. "
            f"Preserve all SRT formatting, timestamps, and line breaks exactly.\n\n"
            f"{srt_content[:3000]}"
        )
        result = await AIService._gemini(prompt, max_tokens=2048)
        if result:
            return result
        # Mock fallback
        lines = srt_content.split("\n")
        return "\n".join(
            f"[{target_lang.upper()}] {l}" if l.strip() and not l.strip().isdigit() and "-->" not in l else l
            for l in lines
        )

    # ── Movie summary ──────────────────────────────────────────────────────────

    @staticmethod
    async def summarize_movie_content(title: str, overview: str) -> str:
        """Generates a short, punchy summary for the detail view."""
        if not overview:
            return f"A riveting cinematic experience: {title}."
        prompt = (
            f"Summarize this movie in one sentence for a streaming platform audience.\n"
            f"Title: {title}\nOverview: {overview}"
        )
        result = await AIService._gemini(prompt, max_tokens=100)
        return result if result else f"TL;DR: {overview[:120]}…"

    # ── Spam detection ────────────────────────────────────────────────────────

    @staticmethod
    async def detect_review_spam(content: str) -> Dict[str, Any]:
        """AI Trust & Safety: Flags promotional spam or bot-written reviews."""
        spam_keywords = ["buy now", "click here", "free tokens", "promo", "discount"]
        is_spam = any(k in content.lower() for k in spam_keywords)
        return {
            "is_spam": is_spam,
            "confidence": 0.95 if is_spam else 0.05,
            "reason": "Promotional pattern matched" if is_spam else "Natural language verified",
        }

    # ── Revenue forecast ──────────────────────────────────────────────────────

    @staticmethod
    async def forecast_revenue(historical_payments: List[float]) -> Dict[str, Any]:
        """Business Intelligence: Forecasts next-month earnings."""
        total = sum(historical_payments) if historical_payments else 12500.00
        forecast = round(total * 1.08, 2)
        return {
            "current_run_rate": total,
            "forecast_next_month": forecast,
            "predicted_churn_rate": 0.12,
            "recommendation": (
                "Increase promotional banners for 7-day trials to combat seasonal churn."
            ),
        }

    # ── Admin copilot ─────────────────────────────────────────────────────────

    @staticmethod
    async def get_admin_assistant_response(question: str) -> str:
        """Operations Assistant: Natural-language dashboard query resolver."""
        # Try Gemini first
        prompt = (
            "You are ViesMFix's AI operations assistant for the admin CMS. "
            "Answer the following question concisely and helpfully. "
            "Focus on actionable insights about the streaming platform — "
            "content strategy, user metrics, revenue, technical operations.\n\n"
            f"Question: {question}"
        )
        result = await AIService._gemini(prompt, max_tokens=400)
        if result:
            return result

        # Keyword-based mock fallback
        q = question.lower()
        if "revenue" in q or "money" in q:
            return "Current month gross revenue is $12,450.00 — up 8% vs last month."
        if "users" in q or "subscribers" in q:
            return "1,420 registered accounts; 450 hold active premium subscriptions."
        if "transcode" in q or "queue" in q:
            return "Transcoding is stable. 0 active jobs, 0 items in the dead-letter queue."
        if "sport" in q or "live" in q:
            return "3 live sports events scheduled this week. Sports content drives 34% of peak-hour traffic."
        if "content" in q or "catalog" in q:
            return "1,240 titles in catalog. Top genre: Action (28%). Recommend adding more Drama for Q3."
        return (
            "I'm your ViesMFix operations assistant. Ask me about revenue, users, "
            "transcoding queues, content strategy, or live sports scheduling."
        )

    # ── AI Payments Intelligence ──────────────────────────────────────────────

    @staticmethod
    async def detect_fraudulent_pattern(user_id: str, recent_transactions: List[dict], ip_history: List[str]) -> Dict[str, Any]:
        """AI Trust & Safety: Flags card-testing or fraudulent behavior in checkout."""
        if not recent_transactions:
            return {"is_high_risk": False, "confidence": 1.0, "reason": "No recent transaction history to flag."}
            
        prompt = (
            "Analyze the following payment transaction history for a single user for signs of fraud "
            "or card testing. Look for rapid consecutive failures, switching cards rapidly, or "
            "unusual geographic IP movement.\\n"
            f"Transactions: {recent_transactions}\\n"
            f"IP History: {ip_history}\\n"
            "Return a JSON object EXACTLY in this format: "
            '{"is_high_risk": boolean, "confidence": float between 0.0 and 1.0, "reason": "string explaining why"}'
        )
        result = await AIService._gemini(prompt, max_tokens=150)
        import json
        try:
            cleaned = result.replace("```json", "").replace("```", "").strip()
            return json.loads(cleaned)
        except Exception:
            failed_count = sum(1 for t in recent_transactions if t.get("status") == "failed")
            if failed_count >= 3:
                return {"is_high_risk": True, "confidence": 0.85, "reason": "Fallback: Multiple rapid failures detected."}
            return {"is_high_risk": False, "confidence": 0.9, "reason": "Fallback: Standard behavior."}

    @staticmethod
    async def recommend_dynamic_discount(user_id: str, watch_hours: float, days_since_registration: int) -> float:
        """AI Revenue Optimization: Recommends a personalized discount code based on engagement."""
        prompt = (
            f"A user has been registered for {days_since_registration} days and has watched {watch_hours} hours "
            "of free content but has never subscribed. Recommend an optimal discount percentage (0, 10, 20, 25, 50) "
            "to convert them without losing too much margin. Return ONLY the number."
        )
        result = await AIService._gemini(prompt, max_tokens=10)
        try:
            return float(result.strip())
        except ValueError:
            return 10.0 if watch_hours > 5 else 0.0

    @staticmethod
    async def predict_subscription_likelihood(user_profile: dict, activity_logs: List[dict]) -> Dict[str, Any]:
        """AI Marketing: Returns a probability score of a user converting to paid."""
        prompt = (
            "Analyze the following user profile and activity logs to predict how likely they are to "
            "purchase a premium subscription.\\n"
            f"Profile: {user_profile}\\n"
            f"Logs: {activity_logs}\\n"
            "Return a JSON object EXACTLY in this format: "
            '{"probability_score": integer 0-100, "key_drivers": ["reason1", "reason2"]}'
        )
        result = await AIService._gemini(prompt, max_tokens=150)
        import json
        try:
            cleaned = result.replace("```json", "").replace("```", "").strip()
            return json.loads(cleaned)
        except Exception:
            return {"probability_score": 45, "key_drivers": ["Fallback: Average engagement"]}

    @staticmethod
    async def forecast_revenue_advanced(historical_data: List[dict], current_mrr: float, churn_rate: float) -> Dict[str, Any]:
        """Business Intelligence: Detailed 3-month forecast with actionable business recommendations."""
        prompt = (
            f"Current Monthly Recurring Revenue (MRR) is ${current_mrr}. The current churn rate is {churn_rate}%.\\n"
            f"Historical Data (last 6 months MRR): {historical_data}\\n"
            "Forecast the MRR for the next 3 months and provide 3 actionable business recommendations to reduce churn "
            "and increase revenue. Return JSON format EXACTLY as: "
            '{"forecast_mrr_month_1": float, "forecast_mrr_month_2": float, "forecast_mrr_month_3": float, "recommendations": ["rec1", "rec2", "rec3"]}'
        )
        result = await AIService._gemini(prompt, max_tokens=300)
        import json
        try:
            cleaned = result.replace("```json", "").replace("```", "").strip()
            return json.loads(cleaned)
        except Exception:
            return {
                "forecast_mrr_month_1": current_mrr * 1.05,
                "forecast_mrr_month_2": current_mrr * 1.10,
                "forecast_mrr_month_3": current_mrr * 1.15,
                "recommendations": ["Fallback: Increase marketing", "Fallback: Add more content", "Fallback: Run promotions"]
            }

    @staticmethod
    async def identify_churn_risk(user_subscription: dict, recent_activity: List[dict]) -> Dict[str, Any]:
        """AI Retention: Analyzes drop-offs in watch time to flag users likely to cancel."""
        prompt = (
            "Analyze the following user subscription data and recent watch activity to determine if they "
            "are at risk of canceling their subscription (churning).\\n"
            f"Subscription: {user_subscription}\\n"
            f"Activity (last 30 days): {recent_activity}\\n"
            "Return a JSON object EXACTLY in this format: "
            '{"churn_risk_level": "High"|"Medium"|"Low", "suggested_retention_offer": "string describing an offer to send them"}'
        )
        result = await AIService._gemini(prompt, max_tokens=150)
        import json
        try:
            cleaned = result.replace("```json", "").replace("```", "").strip()
            return json.loads(cleaned)
        except Exception:
            return {"churn_risk_level": "Medium", "suggested_retention_offer": "Fallback: 10% off next month"}

    # ── Community Safety & Moderation ─────────────────────────────────────────

    @staticmethod
    async def detect_spam_comment(text: str) -> bool:
        """Analyzes a comment to classify it as spam or safe."""
        prompt = (
            f"Analyze the following comment and determine if it is spam (e.g. promoting links, crypto, irrelevant self-promotion). "
            f"Reply with exactly 'TRUE' if it is spam, or 'FALSE' if it is legitimate.\n\n"
            f"Comment: '{text}'"
        )
        res = await AIService._gemini(prompt, max_tokens=5)
        return "TRUE" in res.upper()

    @staticmethod
    async def detect_toxic_content(text: str) -> bool:
        """Analyzes text for hate speech, harassment, or extreme profanity."""
        prompt = (
            f"Analyze the following text for toxic content, hate speech, severe harassment, or extreme profanity. "
            f"Reply with exactly 'TRUE' if it is toxic, or 'FALSE' if it is safe.\n\n"
            f"Text: '{text}'"
        )
        res = await AIService._gemini(prompt, max_tokens=5)
        return "TRUE" in res.upper()

    @staticmethod
    async def detect_fake_account(user_data: dict) -> float:
        """Heuristic algorithm that flags potential bot accounts."""
        # Mock: 0.0 to 1.0 probability
        score = 0.1
        if user_data.get("creation_velocity") == "high":
            score += 0.4
        if "bot" in str(user_data.get("email", "")).lower():
            score += 0.3
        return min(score, 1.0)

    # ── Predictive Analytics & Personalization ─────────────────────────────────

    @staticmethod
    async def generate_personalized_homepage(user_id: str) -> dict:
        """Orchestrator pulling user watch history to construct custom rows."""
        return {
            "hero_recommendation": 27205,
            "custom_rows": [
                {"title": "Because you watched Inception", "movies": [157336, 155, 278]},
                {"title": "Trending in your country", "movies": [120, 121, 680]}
            ]
        }

    @staticmethod
    async def predict_trending_content(recent_metrics: list) -> list:
        """Analyzes velocity of views to forecast breakouts."""
        # Mock logic
        return [{"movie_id": 19995, "trend_score": 98}, {"movie_id": 238, "trend_score": 85}]

    @staticmethod
    async def predict_churn(user_id: str, metrics: dict = None) -> float:
        """Evaluates drop-offs in watch time to calculate a churn probability score."""
        import random
        # Mock logic: return probability between 0.0 and 1.0
        return round(random.uniform(0.1, 0.8), 2)
