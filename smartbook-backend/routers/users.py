from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

import models
import schemas
import security
from database import get_db

router = APIRouter(prefix="/users", tags=["Users"])


def profile_response(user: models.User, profile: models.UserProfile | None):
    return schemas.UserProfileResponse(
        id=user.id,
        email=user.email,
        role=user.role,
        is_active=user.is_active,
        display_name=profile.display_name if profile else None,
        bio=profile.bio if profile else None,
        avatar_url=profile.avatar_url if profile else None,
    )


@router.get("/me", response_model=schemas.UserProfileResponse)
def read_users_me(
    current_user: models.User = Depends(security.get_current_user),
    db: Session = Depends(get_db),
):
    return profile_response(current_user, db.get(models.UserProfile, current_user.id))


@router.patch("/me", response_model=schemas.UserProfileResponse)
def update_users_me(
    request: schemas.ProfileUpdate,
    current_user: models.User = Depends(security.get_current_user),
    db: Session = Depends(get_db),
):
    # Serialize edits for this account, including its first profile creation.
    db.query(models.User.id).filter_by(id=current_user.id).with_for_update().one()
    profile = db.get(models.UserProfile, current_user.id)
    if profile is None:
        profile = models.UserProfile(user_id=current_user.id)
        db.add(profile)

    for name, value in request.model_dump(mode="json", exclude_unset=True).items():
        setattr(profile, name, value)

    db.commit()
    return profile_response(current_user, profile)
