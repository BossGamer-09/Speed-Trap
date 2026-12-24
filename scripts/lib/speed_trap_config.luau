--!nonstrict
-- Speed Trap settings. Edit, save, and VISE reloads the script (enable_luau_watch = true in vise.ini).
-- Speeds are in mph, money in game dollars, "days" are game days.
return {
    enabled = true,

    -- ================================================================ speed limits
    -- 1 to 5 mph over: a warning. 6 or more: a ticket. 40 or more: reckless driving (wanted star).
    warn_from_mph = 1,
    ticket_from_mph = 6,
    reckless_from_mph = 40,
    reckless_wanted_level = 1,

    default_limit_mph = 45,
    limits_mph = { residential = 30, city = 40, highway = 55, freeway = 70 },
    -- Street-name words that pick a road class (checked in this order, case ignored).
    road_keywords = {
        { class = "freeway", words = { "interstate", "i-95", "i-75", "i-4", "turnpike", "expressway", "expwy", "freeway", "parkway", "pkwy", "tollway" } },
        { class = "highway", words = { "highway", "hwy", "us-", "us ", "sr-", "state road", "causeway", "bridge", "overseas" } },
        { class = "residential", words = { "court", " ct", "lane", " ln", "circle", "terrace", "way", "place", " pl" } },
    },

    -- ================================================================ weather and night
    -- In rain the ticket threshold drops by this many mph (you get ticketed sooner).
    wet_ticket_drop_mph = 4,
    wet_weather = { "RAIN", "THUNDER", "RAINY", "STORM", "THUNDERSTORM", "HURRICANE", "TROPICAL_STORM", "DRIZZLE", "SHOWERS" },
    -- At night fewer cops run radar: this share of them do.
    night_from_hour = 22,
    night_to_hour = 5,
    night_radar_share = 0.45,
    -- Each patrol car's speed gear, rolled per car (shares add up to 1). Based on how Florida agencies work:
    -- radar and laser are both approved, gear and certified operators are spread unevenly, and many
    -- officers keep radar on standby and fire it only at a target ("instant-on").
    --   off      no radar running (not equipped, or busy with other calls)
    --   constant always transmitting: the detector warns you early, from well beyond radar range
    --   instant  silent until the officer fires a short burst at traffic: little or no warning
    --   laser    a lidar gun: clocks you like radar but a radar detector can't see it at all
    radar_setups = {
        sheriff = { off = 0.40, constant = 0.25, instant = 0.25, laser = 0.10 },
        police = { off = 0.30, constant = 0.35, instant = 0.25, laser = 0.10 },
    },
    -- On freeways more of the running radar is laser (state troopers on the interstate): this share
    -- of constant/instant cars switch to laser there.
    freeway_laser_share = 0.15,
    -- Instant-on cars fire at other traffic now and then: the chance per second, within this many
    -- times the radar range, and how long a burst lasts (seconds). They always fire when they clock you.
    instant_burst_chance_per_second = 0.08,
    instant_burst_seconds = { 1.2, 2.5 },
    -- An officer who fires at you holds the trigger while tracking you, for this long (seconds).
    instant_track_seconds = { 6, 10 },

    -- ================================================================ radar
    radar_range_m = 55,
    freeway_radar_range_m = 95,
    lock_seconds = 0.4,
    cooldown_seconds = 75,
    -- After any citation (stop, mailed bill or camera), other police ignore your speeding for this
    -- long, unless you go this many mph faster than what you were cited for.
    ticket_grace_seconds = 300,
    ticket_grace_extra_mph = 15,
    warning_cooldown_seconds = 45,
    -- Unseen freeway radar: chance per second of ticket-level speeding with no cop around.
    hidden_radar_chance_per_second = 0.004,

    -- ================================================================ stops
    traffic_stop_chance = 0.6,
    freeway_traffic_stop_chance = 0.7,
    pull_over_seconds = 30,
    evade_distance_m = 220,
    evade_wanted_level = 2,
    write_ticket_seconds = 7,
    sobriety_test_seconds = 8,
    -- Officer mood: chance of a warning instead of a ticket (speeding, weaving and red lights only).
    let_off_chance = 0.12,
    let_off_clean_bonus = 0.18,     -- added when your licence has no points and no recent tickets
    let_off_per_point = 0.02,       -- taken off for each point on your licence

    -- ================================================================ fines
    fine_base = 150,
    fine_per_mph_over = 12,
    reckless_multiplier = 2.0,
    fines = {
        reckless = 500,      -- on top of the speeding fine
        red_light = 250,
        pavement = 300,
        wrong_way = 750,
        weaving = 200,
        dui = 2500,
        suspended = 2000,
        warrant_fee = 500,
        evading = 1500,
        detector = 400,
    },
    fine_cap = 15000,
    mail_bill_fee = 25,

    -- ================================================================ licence points
    points = {
        warning = 0,
        speeding = 2, speeding_16 = 3, speeding_26 = 4,
        zone_extra = 1,          -- school and work zones
        reckless = 5,
        red_light = 3,
        pavement = 3,
        wrong_way = 4,
        weaving = 2,
        dui = 8,
        suspended = 4,
        evading = 3,
    },
    points_expire_days = 14,
    suspension_points = 12,
    suspension_days = 3,
    dui_suspension_days = 5,
    suspended_extra_days = 2,
    -- Police notice a suspended driver, a warrant or a known car after this long in view.
    recognize_seconds = 4,
    recognize_range_m = 45,

    -- ================================================================ repeat offenders and warrants
    repeat_window_days = 7,
    repeat_step = 0.25,          -- +25% per ticket in the window
    repeat_max_multiplier = 2.5,
    warrant_threshold = 3000,    -- unpaid total that brings a warrant (0 = never)
    car_heat_days = 2,           -- a ticketed or evading car stays known this long
    known_car_stop_chance = 0.35, -- chance a cop who recognises a known car (no warrant) pulls it over

    -- ================================================================ court, traffic school, insurance
    -- Contest a ticket from the Traffic Court app (open the ticket, press A / Enter) within this many
    -- game days. You pay the court fee either way; win and the fine is refunded and the points removed,
    -- lose and court costs are added.
    contest_days = 7,
    contest = {
        court_fee = 150,
        costs_if_lost = 250,
        base_chance = 0.5,
        camera_chance = 0.3,      -- cameras have photos
        reckless_chance = 0.2,
        per_mph_over = 0.012,     -- less chance the faster you were
        clean_record_bonus = 0.1, -- no other points on your licence
        min_chance = 0.05,
        max_chance = 0.75,
    },
    -- Traffic school (Shop tab): pay to take points off, once every few game days.
    traffic_school = { price = 500, points = 3, every_days = 7 },
    -- Weekly car insurance, taken from your bank each game week: rises with your points.
    insurance = { enabled = true, base = 60, per_point = 35, suspended_factor = 2.0 },

    -- ================================================================ zones
    school_limit_mph = 20,
    school_hours = { { 7, 9 }, { 14, 16 } },   -- game hours, weekdays only when the weekday can be read
    school_fine_multiplier = 2.0,
    work_zone_drop_mph = 10,
    work_zone_min_mph = 25,
    work_fine_multiplier = 2.0,
    detect_cones = true,
    cone_radius_m = 15,          -- cones must be this close to you (2D)
    cone_max_height_m = 3,       -- and at most this far above or below you
    cones_needed = 5,            -- this many cones at once
    cone_checks_on = 3,          -- on this many checks in a row (one check every 1.5 s) to start a zone
    cone_checks_off = 3,         -- and missing on this many in a row to end it
    -- Road-work props (names confirmed valid in 1.0.2.1 by Kerosene's object list).
    cone_models = {
        "prop_am_roadcone_01a", "prop_am_roadcone_01b", "prop_am_roadcone_01c", "prop_am_roadcone_02a",
        "prop_am_roadcone_02b", "prop_am_roadcone_02c", "prop_am_roadcone_03a", "prop_am_roadcone_light_01a",
        "prop_am_roadcone_light_02a", "prop_am_trafficdrum_01a", "prop_am_trafficdrum_01b", "prop_am_trafficdrum_01c",
        "prop_am_trafficbarricade_01a", "prop_am_trafficbarricade_01b", "prop_am_trafficbarricade_02a",
    },
    camera_threshold_mph = 10,
    camera_cooldown_seconds = 60,
    -- Zones you always want, besides those you mark in the menu:
    -- { kind = "camera", x = 0, y = 0, z = 0, r = 30, preset = true },
    preset_zones = {},

    -- ================================================================ tolls
    toll_point_fee = 3,
    toll_cooldown_seconds = 120,
    toll_roads = true,
    toll_road_words = { "turnpike", "toll", "expressway", "expwy" },
    toll_per_km = 0.15,
    toll_minimum = 1,
    toll_min_metres = 800,

    -- ================================================================ other violations
    red_lights = true,
    red_light_min_speed_mps = 8,
    red_light_cooldown_seconds = 12,
    pavement = true,
    pavement_min_speed_mps = 6,
    wrong_way = true,
    weaving = true,
    weave_min_speed_mps = 20,
    weave_turn_rate = 28,        -- degrees per second
    weave_flips = 4,
    weave_window_seconds = 6,
    detect_drunk = true,
    drunk_shake_seconds = 6,
    -- Chance per second that a cop in range notices a drunk driver.
    dui_notice_chance_per_second = 0.08,

    -- ================================================================ witnesses
    -- People on foot or in other cars within this range may call the police on you.
    witnesses = true,
    witness_radius_m = 25,
    -- Chance per person you pass (each person decides once a minute).
    witness_speeding_chance = 0.04,   -- ticket-level speeding
    witness_reckless_chance = 0.15,   -- 40+ over, pavement, wrong way, weaving
    witness_night_factor = 0.5,       -- fewer people pay attention at night
    -- Seconds before the call reaches the police.
    witness_delay_min = 8,
    witness_delay_max = 20,
    witness_cooldown_seconds = 180,   -- after a call comes in, no other witness calls for this long
    -- Witnesses never fine you. A call puts police on the lookout for your car: for this long, cops
    -- recognise it from further away and twice as fast, and the one who does pulls you over.
    lookout_seconds = 240,
    lookout_range_m = 90,
    -- Show the lookout's search area on the map (a circle of this radius round where you were seen).
    lookout_map_area = true,
    lookout_area_m = 150,
    -- Wanted stars: witness calls, reckless driving and fleeing a stop give stars. They clear when you
    -- pull over and take the ticket. Lose the police and the lookout for your car ends.
    wanted_stars = true,
    -- Every witness call (speeding or reckless) gives this many wanted stars. Chance 1 = always.
    witness_wanted_level = 1,
    witness_wanted_chance = 1.0,
    -- Witness calls send the nearest manned patrol car within this range after you, lights on. It has
    -- this long to get within the arrive distance; until then you can't be done for evading.
    witness_dispatch = true,
    officer_blip = true,              -- mark the patrol car pulling you over on the map
    witness_dispatch_range_m = 400,
    witness_dispatch_seconds = 90,
    witness_dispatch_arrive_m = 60,

    -- ================================================================ HUD, sounds, detector
    -- Opens the Traffic Court app while the phone is on its home screen (the grid holds only two mod
    -- tiles, so its tile may not show). Keyboard key / controller button, or nil to turn off.
    phone_hotkey = "T",
    phone_hotkey_pad = "RS",
    hud_sign = "on",             -- speed-limit sign by the minimap: "on" or "off"
    -- The sign turns orange from this many mph over the limit, and red from the ticket threshold.
    sign_orange_over_mph = 1,
    -- Where the sign sits: middle of the sign as parts of the screen (0-1), and its height.
    -- Also adjustable in F10 > Speed Trap.
    sign_x = 0.113,
    sign_y = 0.861,
    sign_size = 0.07,
    -- true: show the sign only for sign_show_seconds after the limit changes, and while you're over.
    sign_smart = false,
    sign_show_seconds = 6,
    -- A red sign gently pulses.
    sign_pulse = true,
    sounds = true,
    sound_volume = 0.7,
    detector_price = 600,
    detector_range_multiplier = 2.2,
    -- How far the detector hears radar (metres): constant-on Ka carries a long way. The larger of this
    -- and radar range x detector_range_multiplier is used. New cars are swept for once a second; a car
    -- it has picked up is followed until it's out of reach, so the alert fades instead of cutting off.
    detector_reach_m = 350,
    freeway_detector_reach_m = 550,
    detector_volume = 0.6,
    detector_display = true,     -- the dash display (speed, arrow to the radar, band, signal bars)
    detector_x = 0.5,            -- centre of the display, 0..1 across the screen
    detector_y = 0.075,          -- and down the screen (top centre, like a windscreen mount)
    detector_size = 0.085,       -- its height as a share of the screen
    detector_confiscate_chance = 0.5,
    history_size = 40,

    -- ================================================================ spawned radar units and unmarked cars
    -- Share of police cars that are unmarked: the radar detector can't pick them up.
    unmarked_share = 0.15,
    -- Radar detector bands by agency, from the area code in the officer's model name: county sheriffs
    -- run K band, city and state police Ka. Codes: lc Leonard County, kc Kelly County, mc (a county).
    sheriff_codes = { "lc", "kc", "mc" },
    spawn_radar_units = false,
    max_radar_units = 2,
    radar_unit_model = "stanierg2",
    radar_unit_preset = 0x8BDE041C,
    radar_unit_ahead_m = 320,
    radar_unit_despawn_m = 450,
    radar_unit_every_seconds = 45,

    -- ================================================================ police detection
    police_groups = { "COP", "POLICE", "LAW", "SECURITY_GUARD_COP" },

    -- ================================================================ natives with guessed arguments
    -- If the game crashes, vise.log's last [SpeedTrap] "first call of ..." line names the native.
    -- The mod turns that one off by itself on the next launch; you can also set it false here.
    natives = {
        radius_blip = true,        -- MAP::BLIP_ADD_FOR_RADIUS (lookout circle; a point marker otherwise)
        road_speed_limit = true,   -- PATH::_GET_ROAD_NODE_SPEED_LIMIT
        street_name = true,        -- PATH::GET_STREET_NAME_AT_COORD
        is_ped_a_cop = true,       -- PED::_IS_PED_A_COP
        line_of_sight = true,      -- ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY
        siren = true,              -- VEHICLE::SET_VEHICLE_SIREN
        chase = true,              -- TASK::TASK_VEHICLE_CHASE
        preset = true,             -- ENTITY::_OVERRIDE_ENTITY_PRESET (only with spawned radar units)
        stopped_at_lights = true,  -- VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS (red lights)
        cam_shaking = true,        -- CAMERA::IS_GAMEPLAY_CAM_SHAKING (drunk driving)
        weekday = true,            -- CLOCK::GET_CLOCK_DAY_OF_WEEK (school days)
    },

    debug = false,
}
