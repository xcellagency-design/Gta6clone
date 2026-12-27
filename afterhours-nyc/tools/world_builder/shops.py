"""Which invented shop sign suits which kind of business.

The map data says what kind of business stands where. Only the kind is used: the name on the sign is
always one of the invented ones in tools/make_textures.py (same order), never the real business."""
RULES = (  # first match wins; words are looked for in the category; the last field marks street-level trades, which get a shopfront first
    ("deli", (0,), 1), ("diner breakfast", (1,), 1), ("laundromat laundry", (2,), 1), ("tire", (3,), 1), ("chinese asian sushi japanese thai", (4, 25), 1), ("pharmacy drug", (5,), 1), ("barber", (6,), 1), ("money_transfer check_cash atm", (7,), 1), ("seafood fish", (8,), 1),
    ("auto_glass auto_body auto_detail", (9,), 1), ("nail", (10,), 1), ("pizza italian", (11,), 1), ("liquor wine beer_store", (12,), 1), ("hardware plumb roof contractor construction", (13,), 1), ("bagel", (14,), 1), ("tax accountant bookkeep", (15,), 0), ("fabric upholster window_treatment", (16,), 1),
    ("discount dollar department_store shopping", (17,), 1), ("mexican latin taco caribbean", (18,), 1), ("dry_clean cleaning", (19,), 1), ("car_wash", (62,), 1), ("car_rental truck_rental limo", (63,), 1), ("auto_dealer motorcycle_dealer auto_broker auto_leasing", (39,), 1), ("automotive auto_ muffler towing", (20, 9), 1), ("flower florist", (21,), 1),
    ("dent orthodon", (22,), 1), ("mobile_phone telecom", (23,), 1), ("baker dessert cupcake donut ice_cream candy", (24,), 1), ("butcher meat", (26,), 1), ("travel", (27,), 1), ("convenience", (28,), 1), ("optom ophthal eye_care vision", (29,), 1), ("furniture mattress interior_design", (30,), 1), ("computer it_service electronics software", (31,), 1),
    ("insurance", (32,), 0), ("real_estate property_management mortgage apprais", (33,), 0), ("law attorney legal", (34,), 0), ("funeral cemeter", (61,), 1), ("salon hair beauty makeup skin_care", (36,), 1), ("bank credit_union financ trusts invest lender", (37,), 1), ("gas_station fuel", (38,), 1), ("gym fitness martial yoga", (40,), 1), ("spa massage", (41,), 1),
    ("coffee cafe tea", (42,), 1), ("jewel", (43,), 1), ("clothing fashion shoe apparel boutique", (44,), 1), ("freight customs truck cargo logistic warehouse", (45,), 0), ("grocery supermarket market", (46,), 1), ("restaurant food grill", (47,), 1), ("bar pub lounge night_club", (48,), 1), ("school preschool day_care education tutor", (49,), 0),
    ("print sign_mak advertis marketing design", (50,), 0), ("shipping courier post_office delivery", (51,), 1), ("lock security", (52,), 0), ("tobacco vape smoke", (53,), 1), ("therapy counsel psych chiropract rehab", (54,), 0), ("pet veterin", (55,), 1), ("toy party gift hobby sporting", (56,), 1), ("electric hvac", (57,), 0), ("dance music art", (58,), 0), ("worship church religious", (60,), 0),
    ("medic health doctor clinic surgery hospital ology diatr care practice", (35,), 0), ("supply store retail wholesale manufactur", (59,), 1))

def sign_for(category, salt):
    """-> (sign index, street-level trade?) or None when the type says nothing about a shopfront."""
    if not category: return None
    words = category.split("_")
    for keys, signs, street in RULES:
        for k in keys.split():
            if any(w.startswith(k) for w in words) or ("_" in k and k in category) or (k in ("ology", "diatr", "baker") and k in category): return signs[salt % len(signs)], street
    return None
