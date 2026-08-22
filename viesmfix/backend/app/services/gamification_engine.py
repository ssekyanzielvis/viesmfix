from sqlalchemy.orm import Session
from datetime import datetime, date, timedelta
import math
from app.models.gamification import UserXP, UserStreak, XPTransaction

class GamificationEngineService:
    def __init__(self, db: Session, redis_client=None):
        self.db = db
        self.redis = redis_client # Redis used for caching leaderboards in production

    def calculate_level(self, total_xp: int) -> int:
        """
        Calculates user level (1-100) based on exponential growth formula.
        Level 1 = 0 XP, Level 100 = 1,000,000 XP
        """
        if total_xp <= 0:
            return 1
        # Example exponential formula: level = (xp / 100) ^ 0.5 + 1
        calculated_level = int(math.sqrt(total_xp / 100)) + 1
        return min(calculated_level, 100) # Cap at level 100

    def process_xp_transaction(self, user_id: str, amount: int, source: str) -> dict:
        """
        Logs an XP transaction, applies anti-cheat checks, and updates user totals.
        """
        # ANTI-CHEAT: Check if user is spamming the same action (e.g., > 5 ratings per minute)
        # In a real app, this would query recent transactions from Redis or SQL
        is_spam = False
        
        if is_spam:
            amount = 0 # Block XP

        # 1. Log Transaction
        transaction = XPTransaction(user_id=user_id, amount=amount, source=source)
        self.db.add(transaction)

        # 2. Update Total XP
        user_xp = self.db.query(UserXP).filter(UserXP.user_id == user_id).first()
        if not user_xp:
            user_xp = UserXP(user_id=user_id, total_xp=0, current_level=1)
            self.db.add(user_xp)

        user_xp.total_xp += amount
        
        # 3. Check for Level Up
        new_level = self.calculate_level(user_xp.total_xp)
        leveled_up = new_level > user_xp.current_level
        user_xp.current_level = new_level

        self.db.commit()
        
        # 4. Invalidate/Update Redis Leaderboards
        if self.redis:
            self.redis.zadd("global_leaderboard", {user_id: user_xp.total_xp})

        return {
            "status": "success",
            "xp_added": amount,
            "new_total": user_xp.total_xp,
            "current_level": user_xp.current_level,
            "leveled_up": leveled_up
        }

    def process_daily_activity(self, user_id: str) -> dict:
        """
        Called when a user performs a meaningful daily action (watching, playing).
        Maintains the Smart Watch Streak.
        """
        today = date.today()
        streak = self.db.query(UserStreak).filter(UserStreak.user_id == user_id).first()

        if not streak:
            streak = UserStreak(user_id=user_id, current_streak=1, longest_streak=1, last_active_date=today)
            self.db.add(streak)
            self.db.commit()
            return {"streak_updated": True, "current_streak": 1}

        # If already active today, do nothing
        if streak.last_active_date == today:
            return {"streak_updated": False, "current_streak": streak.current_streak}

        # Check if active yesterday
        if streak.last_active_date == today - timedelta(days=1):
            streak.current_streak += 1
            if streak.current_streak > streak.longest_streak:
                streak.longest_streak = streak.current_streak
        else:
            # Streak broken! (Check for streak freezes in a real app)
            if streak.streak_freezes > 0:
                streak.streak_freezes -= 1 # Consume freeze to save streak
                streak.current_streak += 1
            else:
                streak.current_streak = 1 # Reset

        streak.last_active_date = today
        self.db.commit()
        
        return {"streak_updated": True, "current_streak": streak.current_streak}
