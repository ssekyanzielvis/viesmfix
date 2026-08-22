from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from pydantic import BaseModel, Field
from typing import List, Optional, Dict, Any
import uuid

router = APIRouter()

class CategoryCreate(BaseModel):
    name: str
    slug: str
    description: Optional[str] = None
    type: str = 'static'
    criteria: Dict[str, Any] = Field(default_factory=dict)
    sort_order: int = 0
    is_active: bool = True
    is_featured: bool = False

class CategoryUpdate(BaseModel):
    name: Optional[str] = None
    slug: Optional[str] = None
    description: Optional[str] = None
    type: Optional[str] = None
    criteria: Optional[Dict[str, Any]] = None
    sort_order: Optional[int] = None
    is_active: Optional[bool] = None
    is_featured: Optional[bool] = None

class ContentCategoryAdd(BaseModel):
    content_type: str
    content_id: str

@router.get("/")
async def list_categories(db: AsyncSession = Depends(get_db)):
    try:
        res = await db.execute(text("SELECT id, name, slug, description, type, criteria, sort_order, is_active, is_featured FROM categories ORDER BY sort_order ASC"))
        rows = res.all()
        return [
            {
                "id": r[0], "name": r[1], "slug": r[2], "description": r[3],
                "type": r[4], "criteria": r[5], "sort_order": r[6],
                "is_active": r[7], "is_featured": r[8]
            } for r in rows
        ]
    except Exception as e:
        return []

@router.post("/")
async def create_category(category: CategoryCreate, db: AsyncSession = Depends(get_db)):
    import json
    try:
        res = await db.execute(
            text(
                "INSERT INTO categories (name, slug, description, type, criteria, sort_order, is_active, is_featured) "
                "VALUES (:name, :slug, :description, :type, :criteria, :sort_order, :is_active, :is_featured) RETURNING id"
            ),
            {
                "name": category.name, "slug": category.slug, "description": category.description,
                "type": category.type, "criteria": json.dumps(category.criteria), "sort_order": category.sort_order,
                "is_active": category.is_active, "is_featured": category.is_featured
            }
        )
        cat_id = res.scalar()
        await db.commit()
        return {"id": cat_id, "message": "Category created successfully"}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=400, detail=str(e))

@router.put("/{category_id}")
async def update_category(category_id: str, category: CategoryUpdate, db: AsyncSession = Depends(get_db)):
    import json
    updates = []
    params = {"id": category_id}
    
    for key, value in category.dict(exclude_unset=True).items():
        if key == "criteria":
            updates.append(f"{key} = :{key}")
            params[key] = json.dumps(value)
        else:
            updates.append(f"{key} = :{key}")
            params[key] = value
            
    if not updates:
        return {"message": "No changes provided"}
        
    try:
        sql = f"UPDATE categories SET {', '.join(updates)} WHERE id = :id"
        await db.execute(text(sql), params)
        await db.commit()
        return {"message": "Category updated successfully"}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=400, detail=str(e))

@router.delete("/{category_id}")
async def delete_category(category_id: str, db: AsyncSession = Depends(get_db)):
    try:
        await db.execute(text("DELETE FROM categories WHERE id = :id"), {"id": category_id})
        await db.commit()
        return {"message": "Category deleted successfully"}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=400, detail=str(e))

@router.post("/{category_id}/content")
async def add_content_to_category(category_id: str, payload: ContentCategoryAdd, db: AsyncSession = Depends(get_db)):
    try:
        await db.execute(
            text(
                "INSERT INTO content_categories (category_id, content_type, content_id) "
                "VALUES (:cid, :ctype, :c_id) ON CONFLICT DO NOTHING"
            ),
            {"cid": category_id, "ctype": payload.content_type, "c_id": payload.content_id}
        )
        await db.commit()
        return {"message": "Content added to category successfully"}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=400, detail=str(e))

@router.delete("/{category_id}/content/{content_id}")
async def remove_content_from_category(category_id: str, content_id: str, db: AsyncSession = Depends(get_db)):
    try:
        await db.execute(
            text("DELETE FROM content_categories WHERE category_id = :cid AND content_id = :c_id"),
            {"cid": category_id, "c_id": content_id}
        )
        await db.commit()
        return {"message": "Content removed from category successfully"}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=400, detail=str(e))
