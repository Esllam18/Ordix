"""Initial owner-provided labels; extra main variants are suggestions only."""
from copy import deepcopy

TYPES = [
  {
    "ar": "مدني",
    "en": "Civil",
    "source": "owner"
  },
  {
    "ar": "كهربي (تركيبات)",
    "en": "Electrical (installations)",
    "source": "owner"
  },
  {
    "ar": "كهربي ومدني",
    "en": "Electrical and civil",
    "source": "owner"
  },
  {
    "ar": "إعادة الشيء لأصله",
    "en": "Reinstatement",
    "source": "owner"
  },
  {
    "ar": "رئيسي",
    "en": "Main",
    "source": "owner"
  },
  {
    "ar": "رئيسي مدني",
    "en": "Main civil",
    "source": "owner"
  },
  {
    "ar": "رئيسي كهربي (تركيبات)",
    "en": "Main electrical (installations)",
    "source": "suggested"
  },
  {
    "ar": "رئيسي كهربي ومدني",
    "en": "Main electrical and civil",
    "source": "suggested"
  }
]


def claim_types():
    return {"types":deepcopy(TYPES),"custom_allowed":True}
