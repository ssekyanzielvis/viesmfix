from sqlalchemy.orm import Session
from app.models.dna_models import UserTasteVector, TasteCompatibility, PersonalityArchetype
import json

class MovieDNAEngine:
    def __init__(self, db: Session, ai_client=None):
        self.db = db
        self.ai = ai_client # E.g., Gemini or OpenAI client for deep semantic matching

    def update_user_vector(self, user_id: str, event_type: str, metadata: dict):
        """
        Dynamically updates the user's affinity vectors based on real-time events.
        event_type could be 'WATCHED_MOVIE', 'SUBMITTED_REVIEW', 'PLAYED_QUIZ'
        """
        vector = self.db.query(UserTasteVector).filter(UserTasteVector.user_id == user_id).first()
        if not vector:
            vector = UserTasteVector(user_id=user_id)
            self.db.add(vector)

        # Example: Updating Genre Affinity based on watch time
        if event_type == 'WATCHED_MOVIE':
            genres = metadata.get('genres', [])
            duration_watched = metadata.get('duration_watched_minutes', 0)
            
            # Simple linear affinity growth based on minutes watched
            affinity_bump = duration_watched * 0.01 
            
            # Note: SQLAlchemy JSONB mutations require re-assignment to trigger updates
            current_genre_affinity = dict(vector.genre_affinity)
            for genre in genres:
                current_genre_affinity[genre] = current_genre_affinity.get(genre, 0.0) + affinity_bump
            
            vector.genre_affinity = current_genre_affinity

        # Evaluate personality threshold (e.g., if > 50% watch time is pre-1990)
        vector.dominant_personality = self._calculate_archetype(vector)
        self.db.commit()

    def _calculate_archetype(self, vector: UserTasteVector) -> PersonalityArchetype:
        """
        AI heuristics to classify the user's personality based on their vectors.
        """
        # Mock logic. In reality, this would use a clustering algorithm or K-nearest neighbors
        action_score = vector.genre_affinity.get('Action', 0)
        drama_score = vector.genre_affinity.get('Drama', 0)
        
        if action_score > drama_score * 2:
            return PersonalityArchetype.BLOCKBUSTER_FAN
        elif drama_score > action_score * 2:
            return PersonalityArchetype.EMOTIONAL
        
        return PersonalityArchetype.EXPLORER

    def calculate_friend_compatibility(self, user_id_1: str, user_id_2: str) -> TasteCompatibility:
        """
        Calculates the synergy score between two users using cosine similarity of their vectors.
        """
        v1 = self.db.query(UserTasteVector).filter(UserTasteVector.user_id == user_id_1).first()
        v2 = self.db.query(UserTasteVector).filter(UserTasteVector.user_id == user_id_2).first()
        
        if not v1 or not v2:
            return None

        # Simplified math: intersecting shared top genres
        shared_genres = set(v1.genre_affinity.keys()).intersection(set(v2.genre_affinity.keys()))
        
        # Calculate a mock score 0-100 based on shared weight
        score = min(len(shared_genres) * 15, 100)
        
        # Generate AI synergy text
        # In prod: self.ai.generate_text(prompt=f"Why do these users match based on {shared_genres}?")
        ai_summary = f"You both share a deep love for {', '.join(list(shared_genres)[:2])}."

        compatibility = TasteCompatibility(
            user_id_1=user_id_1,
            user_id_2=user_id_2,
            compatibility_score=score,
            shared_genres=list(shared_genres),
            ai_synergy_summary=ai_summary
        )
        
        self.db.add(compatibility)
        self.db.commit()
        
        return compatibility
