# Graph Report - TowerD  (2026-12-17)

## Corpus Check
- 357 files · ~312,874 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 4430 nodes · 11280 edges · 233 communities (203 shown, 30 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 183 edges (avg confidence: 0.81)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Chaos System & Tests
- HUD Rendering
- Python CLI & Audio Tools
- Weather & Chaos Memory
- Tower Build & Combat Stats
- Upgrade HUD Tests
- HUD Runtime & Styles
- Attack FX & Tests
- HUD Upgrade Panel
- Benchmark & Persistence Tests
- HUD Input & Controls
- HUD Layout
- Board Rules & Portal Tests
- Simulation Core & Persistence
- Expeditions v3 Design
- Link HUD Tests
- M1.1 Upgrade Tests
- Waves & Formations
- Expedition Overlay UI
- Campaign & Wave Tests
- Portal & Mode Tests
- Weather Reactions & Adaptations
- M6 Combat Tests
- Actor & Board Art
- Audio Engine & Bus Mix
- Living Combo Engine
- M2 HUD Tests
- Expedition Run State
- HUD Events & Settings
- Tower Attack Effects
- M4 HUD Tests
- Expedition Catalog & Supply
- Game Expeditions Flow
- HUD Mode & Menu Controls
- Expedition Store
- M2 Integration Tests
- Weather & Merge Tests
- World Theme Tests
- Legion Explosive Towers
- M2 Effects Tests
- Painted FX & Tests
- Hotfix HUD Tests
- Combos & Resale Tests
- Living World Visuals
- Sim Core Tests
- Game Controller Core
- Map Branching & Continuity
- Mirror Supply System
- Routes & Portals
- Placement & Projections
- Expedition Model Tests
- Battle Routes Tests
- Tower Linking
- Painted FX & Actors
- Shop Icons Tests
- Poison Link Tests
- Status Bar Tests
- Combo & Invocation Art
- Map Preview UI
- Road Texture Tests
- Map Picker Tests
- Campaign & Capture Tests
- Reactive Waves Design
- Boot & HUD Smoke Tests
- Menu Overlay UI
- M3 Stress Tests
- Upgrade Preview HUD Tests
- Upgrade Preview Tests
- Visual Routes Tests
- Link Value Tests
- Tower Parts & Assembly
- Elementalist Lightning Towers
- Living Combos System
- Reactive Mode README
- Ritual Gameplay Screenshot
- M1.1 Auto Link Tests
- M3 HUD Tests
- Settings Screen UI
- Expedition Rules
- Laser Chain & Tests
- Weather Art & Event Banner
- Road Vines & Route Motion
- Cult Curse Towers
- Meadow & Epoch Sky
- Release & Benchmark Scripts
- Effects Runtime
- Map Flow Tests
- Visual Motion Tests
- Expeditions Catalog Build Tools
- Expedition Supply Actions
- Combat Flow & Damage
- Portal Restore Tests
- Reaction & Epoch Art
- Terrain Layer UI
- Tower Growth & Energy
- M6 Vfx Test Tests
- Palette Touch Tests
- Impact Layer UI
- Grove UI Tests
- Nature Tower Effects
- Reactive UI Screenshot
- Status Effects Catalog
- Combos & Balance Probes
- Hotfix Gameplay Tests
- Glade Light & Atlas
- UI Kit & Status Capture
- World Theme
- Spell Effects Sprite Sheet
- M5 Acceptance Tests
- Battle Audio & Tests
- OpenCode Game Roles
- Colossus Gameplay Screenshot
- Expedition Bag Tests
- Roles & Tower Combat
- M6 QA Tests
- Asset Gallery & Tests
- Chronicle System
- Placement Layer UI
- Onboarding UI & Tests
- M2 Effects Test Harness
- Chrono Tower Effects
- Battle Timeline & Spawn
- Talents System
- Talent Traits Tests
- Expedition Sim Tests
- Wave Generation & Curve
- Expedition Supplies Tests
- Architecture Docs
- Reduced Effects Screenshot
- 150 FPS Optimization Plan
- Menu Embers & Models
- Menu Maps UI
- M3 Save Tests
- OpenCode Docs & UI Roles
- Alchemy Tower Effects
- Chains Event Gameplay Screenshot
- Discoveries & Journal
- Volley Effects
- Status Icons Module
- Wave Gen Module
- Evolution Tests
- Reactive Tests
- Combo Energy & Tendril
- HUD Base & Wave Bar
- Enemy Materials
- Settings Store
- Player Guide & Code Map
- Expedition Mirror Tests
- Main Menu Screen
- Enemy Movement
- Expedition Overlay Base
- Grove UI
- M6 Menu Tests
- Expedition Route Tests
- Scenery Fit Tests
- Epoch Themes Preview
- Event Page Screenshot
- Crossing System
- Fauna Motion & Bestiary
- Menu Journal UI
- HUD Widgets
- Painted UI
- Projectiles Rendering
- Shot Layer Rendering
- M6 Audio Tests
- OpenCode Architecture Roles
- Glossary Modal Screenshot
- Turret Pressure & Solo Sim
- Hold Sources Tests
- Forest Edges UI
- L10n & Tests
- Actor Art Tests
- Expedition Game Tests
- Curse of Chains Concept
- Colossus Intro Screenshot
- Glossary Screen Screenshot
- Mirror Relic Artwork
- Tower Bake Optimization
- Tower Energy Shader
- Spell Sheet Painter
- Expedition Supplies Icons
- Board Actors & Laser Art
- All Maps Campaign Tests
- Role Probe
- Talents Tests
- APK Build Script
- Expedition History
- Expedition Gift Helpers
- Expedition Start Helpers
- Combat Atlas Tests
- Ground Climate Tests
- Combos-69 Module
- Reactive Capture
- Great Shaman Boss Scene
- Legion Tower Shop UI
- Spawn Module
- Supply Layer UI
- Showcase22 Module
- Visual 1.1 Check
- Visual Menu Capture
- Visual Onboarding Capture
- Visual Shot Capture
- Recipe Bonus Helpers
- Role Probe Harness
- Headless Test Runner
- Icon Splitter Script
- Status Onslaught Haste Slow
- Status Echo Unavailable Void
- Nature Faction UI
- Wave Progress Controls
- Game Run Script
- Alchemists Faction Reference
- Chrono Faction Reference
- Cult Faction Reference
- Elementalists Faction Reference
- Nature Faction Reference
- Alchemists Tab Reference
- Chrono Tab Reference
- Cult Tab Reference
- Elementalists Tab Reference
- Alchemists Tribe
- Chrono Tribe
- Cult Tribe
- Elementalists Tribe
- Nature Tribe
- Alchemists Faction Tab
- Chrono Faction Tab
- Cult Faction Tab
- Elementalists Faction Tab
- Integrity Resource UI
- Nature Faction Tab
- Reward Node

## God Nodes (most connected - your core abstractions)
1. `build()` - 116 edges
2. `new_game()` - 65 edges
3. `step()` - 61 edges
4. `start_wave()` - 59 edges
5. `restore()` - 59 edges
6. `Изменить (46)` - 47 edges
7. `Эпохи Хаоса` - 40 edges
8. `bind()` - 34 edges
9. `Волны и реакции мира` - 31 edges
10. `point()` - 30 edges

## Surprising Connections (you probably didn't know these)
- `Autoload (singleton) design` --semantically_similar_to--> `Match persistence and saves (sim/persistence.gd, m2/save_reader.gd, checkpoint_store.gd)`  [INFERRED] [semantically similar]
  .opencode/agents/godot-architect.md → docs/architecture/yggdrasil.md
- `Yggdrasil player guide (PLAY.txt, v2.2.0)` --semantically_similar_to--> `Controls reference (docs/controls.md)`  [INFERRED] [semantically similar]
  yggdrasil/PLAY.txt → docs/controls.md
- `Godot Debugger` --semantically_similar_to--> `Build and test tooling (tools/*.sh)`  [INFERRED] [semantically similar]
  .opencode/agents/godot-debugger.md → README.md
- `QA Tester` --semantically_similar_to--> `Build and test tooling (tools/*.sh)`  [INFERRED] [semantically similar]
  .opencode/agents/qa-tester.md → README.md
- `Level Designer` --conceptually_related_to--> `Battle controls (W/R/Space/F/Esc, mouse and touch)`  [AMBIGUOUS]
  .opencode/agents/level-designer.md → docs/controls.md

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Шесть великих комбо** — docs_chaos_v4_combos_призматическое_поле, docs_chaos_v4_combos_чёрная_дыра, docs_chaos_v4_combos_сердце_бури, docs_chaos_v4_combos_золотая_роща, docs_chaos_v4_combos_философский_камень, docs_chaos_v4_combos_остановка_времени [EXTRACTED 1.00]
- **Faction Selection Tab Bar** — docs_chaos_v4_reactive_chains_faction_legion, docs_chaos_v4_reactive_chains_faction_cult, docs_chaos_v4_reactive_chains_faction_elementalists, docs_chaos_v4_reactive_chains_faction_chrono, docs_chaos_v4_reactive_chains_faction_nature, docs_chaos_v4_reactive_chains_faction_alchemists [EXTRACTED 1.00]
- **Legion Tower Shop Cards** — docs_chaos_v4_reactive_chains_tower_turret, docs_chaos_v4_reactive_chains_tower_laser, docs_chaos_v4_reactive_chains_tower_rocket_launcher [EXTRACTED 1.00]
- **Battlefield Scene Flow (Portal, Lane, Enemy, Goal Tree)** — docs_chaos_v4_reactive_reduced_chaos_rift_portal, docs_chaos_v4_reactive_reduced_battle_lane, docs_chaos_v4_reactive_reduced_mammoth_enemy, docs_chaos_v4_reactive_reduced_golden_tree [EXTRACTED 1.00]
- **Bottom Build Panel (Faction Tabs and Tower Cards)** — docs_chaos_v4_reactive_reduced_faction_tabs, docs_chaos_v4_reactive_reduced_legion_faction_tab, docs_chaos_v4_reactive_reduced_tower_build_cards, docs_chaos_v4_reactive_reduced_turret_card, docs_chaos_v4_reactive_reduced_laser_card, docs_chaos_v4_reactive_reduced_rocket_launcher_card [EXTRACTED 1.00]
- **Main Menu Navigation Options** — docs_chaos_v4_reactive_title_new_game_button, docs_chaos_v4_reactive_title_expeditions_button, docs_chaos_v4_reactive_title_glossary_button, docs_chaos_v4_reactive_title_settings_button, docs_chaos_v4_reactive_title_exit_button [EXTRACTED 1.00]
- **Title Screen Composition (UI Panel over Yggdrasil Landscape)** — docs_chaos_v4_reactive_title_menu_panel, docs_chaos_v4_reactive_title_title_logo, docs_chaos_v4_reactive_title_background_yggdrasil, docs_chaos_v4_reactive_title_background_landscape [EXTRACTED 1.00]
- **Event Page UI Composition** — docs_chaos_v4_reactive_event_page_curse_of_shackles, docs_chaos_v4_reactive_event_page_chain_icon, docs_chaos_v4_reactive_event_page_encountered_status, docs_chaos_v4_reactive_event_page_narrative_text, docs_chaos_v4_reactive_event_page_page_navigation, docs_chaos_v4_reactive_event_page_back_to_index [EXTRACTED 1.00]
- **Expedition Supplies Icon Set** — docs_expeditions_v3_source_supplies_original_drinking_horn, docs_expeditions_v3_source_supplies_original_blue_potion_bottle, docs_expeditions_v3_source_supplies_original_sprouting_acorn, docs_expeditions_v3_source_supplies_original_lidded_clay_pot, docs_expeditions_v3_source_supplies_original_double_headed_eagle_medallion, docs_expeditions_v3_source_supplies_original_drawstring_pouch [EXTRACTED 1.00]
- **Faction Selection Tabs** — docs_chaos_v4_reactive_colossus_faction_legion, docs_chaos_v4_reactive_colossus_faction_cult, docs_chaos_v4_reactive_colossus_faction_elementalists, docs_chaos_v4_reactive_colossus_faction_chrono, docs_chaos_v4_reactive_colossus_faction_nature, docs_chaos_v4_reactive_colossus_faction_alchemists [EXTRACTED 1.00]
- **Витрина башен фракции «Легион» и их стоимость в материи** — docs_chaos_v4_reactive_ritual_faction_legion, docs_chaos_v4_reactive_ritual_tower_turel, docs_chaos_v4_reactive_ritual_tower_lazer, docs_chaos_v4_reactive_ritual_tower_raketnica, docs_chaos_v4_reactive_ritual_materia_hud [EXTRACTED 1.00]
- **Glossary Category Navigation Menu** — docs_chaos_v4_reactive_glossary_towers_factions, docs_chaos_v4_reactive_glossary_events, docs_chaos_v4_reactive_glossary_verigi, docs_chaos_v4_reactive_glossary_opponents, docs_chaos_v4_reactive_glossary_combo [EXTRACTED 1.00]
- **Glossary Category Navigation Menu** — docs_chaos_v4_reactive_td_glossary_towers_and_factions, docs_chaos_v4_reactive_td_glossary_events, docs_chaos_v4_reactive_td_glossary_verigi, docs_chaos_v4_reactive_td_glossary_enemies, docs_chaos_v4_reactive_td_glossary_combo [EXTRACTED 1.00]
- **Graphics and Display Effect Toggles** — docs_chaos_v4_reactive_settings_cell_grid_toggle, docs_chaos_v4_reactive_settings_fps_counter_toggle, docs_chaos_v4_reactive_settings_shot_effects_toggle, docs_chaos_v4_reactive_settings_aim_radius_toggle, docs_chaos_v4_reactive_settings_tooltip_notifications_toggle [EXTRACTED 1.00]
- **Выход Великого шамана из разлома (событие волны)** — docs_chaos_v4_reactive_ritual_rift_portal, docs_chaos_v4_reactive_ritual_boss_banner, docs_chaos_v4_reactive_ritual_great_shaman [EXTRACTED 1.00]
- **Rift-to-Golden-Tree Defense Lane** — docs_chaos_v4_reactive_colossus_rift_portal, docs_chaos_v4_reactive_colossus_bridge_lane, docs_chaos_v4_reactive_colossus_tower_segments, docs_chaos_v4_reactive_colossus_golden_tree [EXTRACTED 1.00]
- **Legion Tower Selection Cards** — docs_chaos_v4_reactive_colossus_tower_turel, docs_chaos_v4_reactive_colossus_tower_lazer, docs_chaos_v4_reactive_colossus_tower_raketnitsa [EXTRACTED 1.00]
- **Legion Tower Shop Cluster** — docs_chaos_v4_reactive_single_row_faction_tab_bar, docs_chaos_v4_reactive_single_row_tower_shop_cards, docs_chaos_v4_reactive_single_row_turret_card, docs_chaos_v4_reactive_single_row_laser_card, docs_chaos_v4_reactive_single_row_rocket_launcher_card, docs_chaos_v4_reactive_single_row_materia_resource [EXTRACTED 1.00]
- **Rift Instability to Colossus Spawn Flow** — docs_chaos_v4_reactive_td_colossus_intro_overlapping_summon, docs_chaos_v4_reactive_td_colossus_intro_rift_instability, docs_chaos_v4_reactive_td_colossus_intro_colossus, docs_chaos_v4_reactive_td_colossus_intro_colossus_intro_overlay [EXTRACTED 1.00]
- **Single-Row Defense Layout** — docs_chaos_v4_reactive_single_row_tower_pad_row, docs_chaos_v4_reactive_single_row_winding_enemy_path, docs_chaos_v4_reactive_single_row_purple_portal, docs_chaos_v4_reactive_single_row_golden_life_tree [EXTRACTED 1.00]
- **Ряд из шести фракций башен в нижней панели** — docs_chaos_v4_reactive_ritual_faction_legion, docs_chaos_v4_reactive_ritual_faction_kult, docs_chaos_v4_reactive_ritual_faction_elementalisty, docs_chaos_v4_reactive_ritual_faction_chrono, docs_chaos_v4_reactive_ritual_faction_priroda, docs_chaos_v4_reactive_ritual_faction_alhimiki [EXTRACTED 1.00]
- **Sound Settings Controls** — docs_chaos_v4_reactive_settings_master_volume_slider, docs_chaos_v4_reactive_settings_music_slider, docs_chaos_v4_reactive_settings_sfx_slider, docs_chaos_v4_reactive_settings_interface_sounds_toggle [EXTRACTED 1.00]
- **Top HUD Status Cluster** — docs_chaos_v4_reactive_single_row_top_hud, docs_chaos_v4_reactive_single_row_materia_resource, docs_chaos_v4_reactive_single_row_integrity_health, docs_chaos_v4_reactive_single_row_wave_progress, docs_chaos_v4_reactive_single_row_shaman_tower_lock [EXTRACTED 1.00]
- **Восемь эпох Хаоса** — docs_chaos_v4_weather_пепельный_век, docs_chaos_v4_weather_пробуждение_терновника, docs_chaos_v4_weather_вечная_мерзлота, docs_chaos_v4_weather_ионизация, docs_chaos_v4_weather_золотая_лихорадка, docs_chaos_v4_weather_споровый_век, docs_chaos_v4_weather_разрыв_времени, docs_chaos_v4_weather_преломление [EXTRACTED 1.00]
- **Arcane and Temporal Spell Icons** — yggdrasil_tests_assets_spells_prismatic_light, yggdrasil_tests_assets_spells_shadow_vortex, yggdrasil_tests_assets_spells_eldritch_eye, yggdrasil_tests_assets_spells_time_magic, yggdrasil_tests_assets_spells_rune_circle [INFERRED 0.85]
- **Chaos epochs, memory and reactions system** — docs_architecture_yggdrasil_chaos_memory, docs_architecture_yggdrasil_chaos_epochs, docs_architecture_yggdrasil_reactions, docs_architecture_yggdrasil_epoch_rendering, yggdrasil_play_chaos_epochs [INFERRED 0.85]
- **HUD Status Bar (Matter, Integrity, Wave)** — docs_chaos_v4_reactive_chains_matter_currency, docs_chaos_v4_reactive_chains_integrity, docs_chaos_v4_reactive_chains_wave_system [INFERRED 0.85]
- **Elemental Destruction Spell Icons** — yggdrasil_tests_assets_spells_fire_burst, yggdrasil_tests_assets_spells_ice_nova, yggdrasil_tests_assets_spells_lightning_burst, yggdrasil_tests_assets_spells_earth_spikes, yggdrasil_tests_assets_spells_meteor_shower, yggdrasil_tests_assets_spells_tornado, yggdrasil_tests_assets_spells_void_vortex [INFERRED 0.85]
- **Epoch Visual Theme Variants** — docs_chaos_v4_epochs_preview_autumn_epoch, docs_chaos_v4_epochs_preview_winter_epoch, docs_chaos_v4_epochs_preview_spring_epoch, docs_chaos_v4_epochs_preview_forest_epoch, docs_chaos_v4_epochs_preview_rain_epoch, docs_chaos_v4_epochs_preview_tropical_epoch, docs_chaos_v4_epochs_preview_dusk_epoch, docs_chaos_v4_epochs_preview_golden_epoch [INFERRED 0.85]
- **Модули реализации экспедиций в Godot** — yggdrasil_scripts_expedition_catalog, yggdrasil_scripts_expedition_rules, yggdrasil_scripts_expedition_run, yggdrasil_scripts_expedition_supply, yggdrasil_scripts_expedition_history, yggdrasil_scripts_expedition_projections, yggdrasil_scripts_expedition_store, yggdrasil_scripts_ui_expedition_overlay [INFERRED 0.85]
- **Faction / tower school tabs** — docs_chaos_v4_reactive_shaman_reduced_legion, docs_chaos_v4_reactive_shaman_reduced_cult, docs_chaos_v4_reactive_shaman_reduced_elementalists, docs_chaos_v4_reactive_shaman_reduced_chrono, docs_chaos_v4_reactive_shaman_reduced_nature, docs_chaos_v4_reactive_shaman_reduced_alchemists [INFERRED 0.85]
- **Легион: доступные башни (Турель, Лазер, Ракетница)** — docs_chaos_v4_reactive_first_curse_tribe_legion, docs_chaos_v4_reactive_first_curse_turret, docs_chaos_v4_reactive_first_curse_laser, docs_chaos_v4_reactive_first_curse_rocket_launcher [INFERRED 0.85]
- **Полный набор девяти вериг и вручение Зеркала** — docs_expeditions_v3_01_design_vow_loyalty, docs_expeditions_v3_01_design_vow_scarcity, docs_expeditions_v3_01_design_vow_irrevocable, docs_expeditions_v3_01_design_vow_solitude, docs_expeditions_v3_01_design_vow_silence, docs_expeditions_v3_01_design_vow_fragility, docs_expeditions_v3_01_design_vow_haste, docs_expeditions_v3_01_design_vow_isolation, docs_expeditions_v3_01_design_vow_oblivion, docs_expeditions_v3_01_design_full_vow_set, docs_expeditions_v3_02_items_blind_mirror, docs_expeditions_v3_03_engine_finalization [INFERRED 0.85]
- **Game development role pipeline (design → architecture → code → scenes → QA)** — _opencode_agents_producer_role, _opencode_agents_game_designer_role, _opencode_agents_godot_architect_role, _opencode_agents_gameplay_programmer_role, _opencode_agents_scene_builder_role, _opencode_agents_qa_tester_role [INFERRED 0.85]
- **Legion faction tower purchase cards** — docs_chaos_v4_reactive_shaman_reduced_legion, docs_chaos_v4_reactive_shaman_reduced_turret, docs_chaos_v4_reactive_shaman_reduced_laser, docs_chaos_v4_reactive_shaman_reduced_rocket_launcher, docs_chaos_v4_reactive_shaman_reduced_matter [INFERRED 0.85]
- **Ornamental frame of the mirror-master artifact** — docs_expeditions_v3_source_mirror_master_gold_wreathed_eye_mirror, docs_expeditions_v3_source_mirror_master_golden_branch_wreath, docs_expeditions_v3_source_mirror_master_golden_wings, docs_expeditions_v3_source_mirror_master_ornate_handle, docs_expeditions_v3_source_mirror_master_bronze_backdrop [INFERRED 0.85]
- **Nature and Vitality Spell Icons** — yggdrasil_tests_assets_spells_thorn_vines, yggdrasil_tests_assets_spells_cherry_blossom, yggdrasil_tests_assets_spells_acid_bubbles, yggdrasil_tests_assets_spells_world_tree [INFERRED 0.85]
- **Четыре реакции давления на оборону** — docs_chaos_v4_reactive_readme_проклятие_оков, docs_chaos_v4_reactive_readme_нестабильность_разлома, docs_chaos_v4_reactive_readme_разлад, docs_chaos_v4_reactive_readme_контроль [INFERRED 0.85]
- **Tower synergy, linking and combo mechanics** — yggdrasil_play_tower_linking, yggdrasil_play_temporal_loop, yggdrasil_play_laser_chain, yggdrasil_play_elemental_interactions, yggdrasil_play_two_banks, yggdrasil_play_combos_journal, docs_architecture_yggdrasil_combos [INFERRED 0.85]
- **Эффекты контроля врагов** — yggdrasil_docs_states_silok, yggdrasil_docs_states_zakhvat, yggdrasil_docs_states_zamorozka, yggdrasil_docs_states_stazis, yggdrasil_docs_states_oglushenie, yggdrasil_docs_states_pustota, yggdrasil_docs_states_otgolosok, yggdrasil_docs_states_okovy, yggdrasil_docs_states_zamedlenie [INFERRED 0.85]
- **Периодический урон по врагам** — yggdrasil_docs_states_yad, yggdrasil_docs_states_gorenie, yggdrasil_docs_states_proklyatie, yggdrasil_docs_states_yadovitoe_oblako, yggdrasil_docs_states_kolyuchie_zarosli [INFERRED 0.85]
- **Страж и его приём** — yggdrasil_docs_states_strazh, yggdrasil_docs_states_strazh_gotovit_priem, yggdrasil_docs_states_okovy [INFERRED 0.85]

## Communities (233 total, 30 thin omitted)

### Community 0 - "Chaos System & Tests"
Cohesion: 0.07
Nodes (87): _absorb(), _can_merge(), _conductor_links(), _configure_fn(), _dist(), _has_fn(), _incubator_child(), _inherit_context() (+79 more)

### Community 1 - "HUD Rendering"
Cohesion: 0.03
Nodes (39): _active_modal(), _board_backdrop(), _board_backdrop_rect(), _chip(), _draw(), _draw_bars(), _draw_board(), _draw_built_portals() (+31 more)

### Community 2 - "Python CLI & Audio Tools"
Cohesion: 0.06
Nodes (24): build(), _analyze_run(), _fps(), _fraction(), _frame_recipes(), _load(), main(), _max_buf() (+16 more)

### Community 3 - "Weather & Chaos Memory"
Cohesion: 0.06
Nodes (58): forecast(), leading(), prepare(), record(), resolve(), restore(), sample(), snapshot() (+50 more)

### Community 4 - "Tower Build & Combat Stats"
Cohesion: 0.05
Nodes (66): _attack_profile(), _cd_mult(), _damage_at(), _damage_row_value(), _dmg_mult(), _expander_bonus(), _fresh_tower_uid(), _interval_at() (+58 more)

### Community 5 - "Upgrade HUD Tests"
Cohesion: 0.07
Nodes (29): _mk_hud(), _push_click(), _push_drag(), _push_press(), _push_release(), _run(), _stat_buttons(), _tmp_settings() (+21 more)

### Community 6 - "HUD Runtime & Styles"
Cohesion: 0.04
Nodes (61): _c(), _cat_const(), _catalog_factions(), _catalog_script(), _chaos_desc(), _chaos_name(), _factions_source(), _flat() (+53 more)

### Community 7 - "Attack FX & Tests"
Cohesion: 0.10
Nodes (59): _shot_fx_primitives(), _shot_ttl_max(), _uses_static_line(), _add(), _base_color(), _c(), _dash_trail(), _disc() (+51 more)

### Community 8 - "HUD Upgrade Panel"
Cohesion: 0.04
Nodes (57): _action_panel_band_height(), _bind_stat_rows(), _clamp_panel_pos(), _confirm_attach(), _cycle_priority(), _do_detach(), _do_sell(), _do_toggle_recipe() (+49 more)

### Community 9 - "Benchmark & Persistence Tests"
Cohesion: 0.07
Nodes (45): _drop(), _ensure_thread(), _worker(), busy(), discard_temp(), request(), take_result(), temp_path() (+37 more)

### Community 10 - "HUD Input & Controls"
Cohesion: 0.05
Nodes (54): _build_message(), _camera_locked(), _clear_selection(), _describe(), _do_build(), _end_palette_drag(), _gui_input(), _handle_tap() (+46 more)

### Community 11 - "HUD Layout"
Cohesion: 0.05
Nodes (51): _center(), _clamp_view(), _enemy_at(), _find_enemy(), _fit_inspector_view(), _inspect_enemy(), _pan_by(), _place_overlays() (+43 more)

### Community 12 - "Board Rules & Portal Tests"
Cohesion: 0.12
Nodes (47): _conflicts(), _is_member(), _is_resonance_member(), _member_component(), _orthogonal(), _portal_window(), _resonance_component(), _sort_cells() (+39 more)

### Community 13 - "Simulation Core & Persistence"
Cohesion: 0.05
Nodes (14): _clear_wave_state(), _primary_route(), _refresh_extra_routes(), _reset_portals(), _reset_to(), _snapshot(), early_start_bonus(), _snapshot() (+6 more)

### Community 14 - "Expeditions v3 Design"
Cohesion: 0.07
Nodes (38): Режим «Экспедиции», Полный набор из девяти вериг за один поход, Экран подготовки экспедиции, Маршрут из пяти боёв, Развилки маршрута экспедиции, Выдача припасов (пять выдач за поход), Дорожный подарок за победу, Вериги (условия похода) (+30 more)

### Community 15 - "Link HUD Tests"
Cohesion: 0.10
Nodes (24): _assert_caption(), _host_with(), _info_lines(), _link_lines(), _mk_hud(), _on_screen(), _run(), _tmp_settings() (+16 more)

### Community 16 - "M1.1 Upgrade Tests"
Cohesion: 0.16
Nodes (40): special_ready(), tower_range(), upgrade_stat(), upgrade_tracks(), _armed(), _run(), approx(), eq() (+32 more)

### Community 17 - "Waves & Formations"
Cohesion: 0.08
Nodes (40): arrange(), phase(), _after_start(), _fresh_id(), _launch_wave(), _launchable(), _prep_time(), _tick_prep() (+32 more)

### Community 18 - "Expedition Overlay UI"
Cohesion: 0.09
Nodes (32): _build_mirror(), _build_replace_confirmation(), _build_result(), _build_route(), _build_setup(), _build_supply(), _clear(), _heading() (+24 more)

### Community 19 - "Campaign & Wave Tests"
Cohesion: 0.20
Nodes (35): active_count(), active_wave_numbers(), can_start(), checkpoint(), next_wave(), queue_waves(), queued_count(), restore() (+27 more)

### Community 20 - "Portal & Mode Tests"
Cohesion: 0.16
Nodes (34): build(), map_name(), new_game(), _run(), ok(), test_best_wave_tracks_on_loss(), test_campaign_wins_after_goal(), test_default_mode_is_endless() (+26 more)

### Community 21 - "Weather Reactions & Adaptations"
Cohesion: 0.11
Nodes (38): Лесной пожар, Адаптация врагов к стихиям, Адаптация ко времени, Адаптация к добыче, Адаптация к корням, Адаптация к огню, Адаптация к свету, Адаптация к холоду (+30 more)

### Community 22 - "M6 Combat Tests"
Cohesion: 0.19
Nodes (36): configure(), _center(), _ensure_portals(), _targets_in_range(), set_target_priority(), target_priority(), toggle_recipe(), _build_resonance() (+28 more)

### Community 23 - "Actor & Board Art"
Cohesion: 0.09
Nodes (29): arc_points(), chaos_marker(), ellipse_points(), enemy_body_rect(), enemy_content(), enemy_eye(), enemy_hp_rect(), enemy_rect() (+21 more)

### Community 24 - "Audio Engine & Bus Mix"
Cohesion: 0.10
Nodes (29): _bus_index(), _create_pool(), _enter_tree(), _find_voice(), _initialize(), _load_raw_wav(), _play(), _ready() (+21 more)

### Community 25 - "Living Combo Engine"
Cohesion: 0.14
Nodes (32): capacitor(), distill(), field(), gravity(), sample(), _attached(), _battery(), _break_ice() (+24 more)

### Community 26 - "M2 HUD Tests"
Cohesion: 0.09
Nodes (10): _mk_hud(), _run(), eq(), MockSim, ok(), test_constants(), test_input_and_legend(), test_m1_fallback() (+2 more)

### Community 27 - "Expedition Run State"
Cohesion: 0.12
Nodes (30): _canonical_json(), _check_selection(), _decode(), _decode_error(), _fail(), _is_integer(), _json_safe(), _make_offer() (+22 more)

### Community 28 - "HUD Events & Settings"
Cohesion: 0.08
Nodes (32): _avoid_notice_overlap(), _begin_event(), _clear_event_banner(), _detect_battle_events(), _ok(), _process(), _refresh_supply_ui(), _setup_nodes() (+24 more)

### Community 29 - "Tower Attack Effects"
Cohesion: 0.11
Nodes (33): _attack_fire(), _attack_rocket(), _attack_roots(), _attack_seeds(), _cell_info(), _claim(), _dmg_for(), _dmg_mult_for() (+25 more)

### Community 30 - "M4 HUD Tests"
Cohesion: 0.22
Nodes (32): _backdrop_rect(), _drag_pan(), _fresh(), _mask_for(), _mk_hud_sized(), _mouse_button(), _mouse_motion(), _near_vec() (+24 more)

### Community 31 - "Expedition Catalog & Supply"
Cohesion: 0.13
Nodes (26): _ensure_loaded(), _fail(), _is_integer(), _require_exact_ids(), _validate_factions(), _validate_legend(), _validate_supplies(), _validate_vows() (+18 more)

### Community 32 - "Game Expeditions Flow"
Cohesion: 0.09
Nodes (32): _begin_expedition_battle(), _expedition_acknowledge_result(), _expedition_axis_changed(), _expedition_axis_cleared(), _expedition_continue(), _expedition_offer_chosen(), _expedition_offer_skipped(), _expedition_to_menu() (+24 more)

### Community 33 - "HUD Mode & Menu Controls"
Cohesion: 0.07
Nodes (32): _ask_reset(), _cycle_mode(), _do_reset_confirm(), _hide_confirm(), _input(), _menu_continue(), _menu_exit(), _menu_expedition() (+24 more)

### Community 34 - "Expedition Store"
Cohesion: 0.16
Nodes (29): is_known_supply(), is_known_vow(), to_dict(), _backup_path(), _decode_profile(), _decode_shell(), _default_profile(), _drop() (+21 more)

### Community 35 - "M2 Integration Tests"
Cohesion: 0.25
Nodes (30): recipe_active(), upgrade(), _armed(), _enemy(), _noid(), _run(), approx(), eq() (+22 more)

### Community 36 - "Weather & Merge Tests"
Cohesion: 0.17
Nodes (28): _build_spawn_plan(), _check_wave_end(), _spawn_enemy(), adaptive(), reset(), wave_cfg(), wave_config(), _initialize() (+20 more)

### Community 37 - "World Theme Tests"
Cohesion: 0.20
Nodes (30): _buttons_in(), _check_layout(), _cleanup(), _click(), _dist(), _find_button(), _find_panel(), _finish() (+22 more)

### Community 38 - "Legion Explosive Towers"
Cohesion: 0.16
Nodes (30): Глубинная ловушка, Грозовая ловушка, Громовая ракета, Звёздная россыпь, Звёздный ливень, Изменить (46), Искровой каскад, Каскад (+22 more)

### Community 39 - "M2 Effects Tests"
Cohesion: 0.28
Nodes (28): attack(), on_hit(), tick(), _new_harness(), _run(), approx(), eq(), ok() (+20 more)

### Community 40 - "Painted FX & Tests"
Cohesion: 0.21
Nodes (28): advance(), draw_list(), is_painted(), observe(), _capture(), _digest(), _first(), _hud() (+20 more)

### Community 41 - "Hotfix HUD Tests"
Cohesion: 0.29
Nodes (28): _fresh(), _mk_hud(), _pal_button(), _push_click(), _push_drag(), _push_press(), _push_release(), _run() (+20 more)

### Community 42 - "Combos & Resale Tests"
Cohesion: 0.12
Nodes (21): combos_test.gd, _update_spawns(), try_combo(), sell(), sell_value(), try_combo(), check(), run() (+13 more)

### Community 43 - "Living World Visuals"
Cohesion: 0.13
Nodes (23): _sync(), draw_cast(), draw_preparation(), fired(), tick(), draw(), entry(), gesture() (+15 more)

### Community 44 - "Sim Core Tests"
Cohesion: 0.27
Nodes (27): _new(), _run(), approx(), eq(), fill_defense(), ok(), test_all_types(), test_area_range_combo() (+19 more)

### Community 45 - "Game Controller Core"
Cohesion: 0.13
Nodes (26): start_score(), _attach_expedition_sim(), _commit_new_match(), _connect_expedition_ui(), _exit_tree(), _expedition_choose_route(), _expedition_mirror_acknowledged(), _expedition_physics() (+18 more)

### Community 46 - "Map Branching & Continuity"
Cohesion: 0.19
Nodes (23): find(), fork_rule_text(), has(), is_fork(), resolve(), route_for(), routes(), stats() (+15 more)

### Community 47 - "Mirror Supply System"
Cohesion: 0.08
Nodes (27): _apply_axis_dict(), _link_adjacent(), attach_allowed(), clear_mirror_axis(), integrity_cap(), mirror_axis_data(), mirror_axis_reflect(), mirror_axis_segment() (+19 more)

### Community 48 - "Routes & Portals"
Cohesion: 0.09
Nodes (27): _cell_valid(), _e_pos(), _in_bounds(), _is_num(), _portal_candidate_for(), _portal_routes(), _pos_on_route(), _rebuild_portals() (+19 more)

### Community 49 - "Placement & Projections"
Cohesion: 0.12
Nodes (14): project_cell(), reflect(), clear_at(), key(), nearest_road(), tick_aim(), run(), run() (+6 more)

### Community 50 - "Expedition Model Tests"
Cohesion: 0.26
Nodes (25): offer_active(), is_blocked(), _advance_to_final_loss(), _choose(), _cleanup(), _cleanup_all(), _equal(), _exercise_full_run() (+17 more)

### Community 51 - "Battle Routes Tests"
Cohesion: 0.22
Nodes (24): ids(), _edge_key(), _straight(), _turn(), build(), kind_for(), neighbors(), strokes() (+16 more)

### Community 52 - "Tower Linking"
Cohesion: 0.10
Nodes (26): _auto_connect(), _gate_view(), _is_better_candidate(), _locked_members(), _nearest_auto_host(), _recipe_valid_for(), attach_error(), _auto_connect() (+18 more)

### Community 53 - "Painted FX & Actors"
Cohesion: 0.14
Nodes (25): draw_satellite(), _emit_comet(), _emit_lash(), _emit_rocket(), _emit_stream(), _key(), _lash_col(), _lash_reach() (+17 more)

### Community 54 - "Shop Icons Tests"
Cohesion: 0.21
Nodes (25): _abs(), _all_ids(), _capture_dir(), _capture_frames(), _cfg(), _check_card(), _check_click(), _check_drag() (+17 more)

### Community 55 - "Poison Link Tests"
Cohesion: 0.15
Nodes (13): attach(), detach(), _probe(), _probe_at_dt(), _run(), _run_wave(), _test_dt(), _test_limits_isolated() (+5 more)

### Community 56 - "Status Bar Tests"
Cohesion: 0.16
Nodes (23): _build_styles(), _build_theme(), _load_settings(), _on_vp_resized(), _ready(), _relayout(), _build_styles(), _build_theme() (+15 more)

### Community 57 - "Combo & Invocation Art"
Cohesion: 0.23
Nodes (21): _point(), ink(), thread(), draw(), _body(), _crystal(), _jaws(), draw() (+13 more)

### Community 58 - "Map Preview UI"
Cohesion: 0.14
Nodes (15): _cell_rect(), _cell_size(), _center_text(), _draw(), _draw_legend(), _legend_item_width(), _origin(), _recompute_bounds() (+7 more)

### Community 59 - "Road Texture Tests"
Cohesion: 0.20
Nodes (22): _scenery_draw(), enemy_death_frame(), enemy_walk_frame(), environment_draw(), rift_draw(), road_draw(), road_key(), road_kind() (+14 more)

### Community 60 - "Map Picker Tests"
Cohesion: 0.26
Nodes (23): _capture_arg(), _capture_map(), _capture_size(), _check_mode_visual(), _cleanup(), _cleanup_overlay(), _count_pressed(), _inside() (+15 more)

### Community 61 - "Campaign & Capture Tests"
Cohesion: 0.13
Nodes (18): campaign_run_test.gd, reactive_campaign.gd, upgrade_pressure.gd, _cheapest_damage_upgrade(), _do_action(), _initialize(), _plan_text(), _purchase_phase() (+10 more)

### Community 62 - "Reactive Waves Design"
Cohesion: 0.11
Nodes (24): Великий шаман, Проклятие оков, effects_attack.gd, Волны и реакции мира, Выводок, Глоссарий событий и комбо, Засада, Караван (+16 more)

### Community 63 - "Boot & HUD Smoke Tests"
Cohesion: 0.10
Nodes (8): _initialize(), run(), shot(), run(), snap(), _run(), _settle(), _shot()

### Community 64 - "Menu Overlay UI"
Cohesion: 0.17
Nodes (20): _after_apply(), _apply_bool(), _apply_cover(), _apply_num(), _branches(), _build_maps(), _build_menu(), _build_settings() (+12 more)

### Community 65 - "M3 Stress Tests"
Cohesion: 0.19
Nodes (22): _context_line(), _hash(), _measure(), _percentile(), _print_report(), _roster_summary(), _run(), _scenario() (+14 more)

### Community 66 - "Upgrade Preview HUD Tests"
Cohesion: 0.33
Nodes (22): _btn(), _expected(), _fresh_with(), _mk_hud(), _num(), _on_screen(), _run(), _text() (+14 more)

### Community 67 - "Upgrade Preview Tests"
Cohesion: 0.31
Nodes (22): _arm_fracas(), _fresh_with(), _hit_gap(), _new_built(), _run(), _tick_damage(), approx(), eq() (+14 more)

### Community 68 - "Visual Routes Tests"
Cohesion: 0.22
Nodes (22): _boot_checks(), _capture(), _check_on_own_route(), _check_road_coverage(), _colours_in_board(), _done(), _fork_pair(), _grab() (+14 more)

### Community 69 - "Link Value Tests"
Cohesion: 0.25
Nodes (21): build_error(), _center(), _diff_table(), _dist_to_route(), _find_row(), _link_proof(), _near_turn(), _print_report() (+13 more)

### Community 70 - "Tower Parts & Assembly"
Cohesion: 0.19
Nodes (20): _draw(), _aperture(), _assembly(), _brew(), _carriage(), _contact(), _dial(), _distill() (+12 more)

### Community 71 - "Elementalist Lightning Towers"
Cohesion: 0.16
Nodes (22): Второе пламя, Грозовой фронт, Иней, Ледяная гроза, Перегрузка, Полярный разряд, Северное сияние, Сердце бури (+14 more)

### Community 72 - "Living Combos System"
Cohesion: 0.21
Nodes (20): compact_test.gd, crossing_test.gd, living_combo_test.gd, Взаимодействия без отдельного рецепта, Два берега, Журнал комбо, Правила запуска комбо, Комбо Иггдрасиля (текущий справочник) (+12 more)

### Community 73 - "Reactive Mode README"
Cohesion: 0.12
Nodes (22): bench.json, reactions.gd, reactive_test.gd, Десятина, Доход и лимит материи, Колосс, Контроль, Мытник (+14 more)

### Community 74 - "Ritual Gameplay Screenshot"
Cohesion: 0.17
Nodes (22): Переключатель «Авто: выкл» (автоприменение способностей), Баннер-объявление «Из разлома выходит Великий шаман», Линия марша врагов от разлома к корневому барьеру справа, Вкладка фракции «Алхимики», Вкладка фракции «Хроно», Вкладка фракции «Элементалисты», Вкладка фракции «Культ», Вкладка фракции «Легион» (выбрана) (+14 more)

### Community 75 - "M1.1 Auto Link Tests"
Cohesion: 0.35
Nodes (20): _new(), _run(), approx(), eq(), ok(), test_auto_connect_does_not_change_existing_link(), test_auto_connect_nearest_and_tie_break(), test_auto_connect_on_build_host() (+12 more)

### Community 76 - "M3 HUD Tests"
Cohesion: 0.32
Nodes (20): _fresh(), _h_gap(), _mk_hud(), _mk_hud_sized(), _run(), _tmp_settings(), _within(), eq() (+12 more)

### Community 77 - "Settings Screen UI"
Cohesion: 0.11
Nodes (21): Settings Screen (Настройки), Aim Hover Radius Toggle (Радиус при наведении, On), Back Button (Назад), Camera Controls Section (УПРАВЛЕНИЕ КАМЕРОЙ), Cell Grid Toggle (Сетка клеток, Off), Effects Display Section (ОТОБРАЖЕНИЕ ЭФФЕКТОВ), FPS Counter Toggle (Счётчик кадров, Off), Graphics Section (ГРАФИКА) (+13 more)

### Community 78 - "Expedition Rules"
Cohesion: 0.24
Nodes (20): error(), _is_integer(), _json_safe(), _valid_id_array(), _valid_string_array(), allows_attach(), allows_combos(), allows_sell() (+12 more)

### Community 79 - "Laser Chain & Tests"
Cohesion: 0.19
Nodes (17): _emitter(), _route(), charge(), collect(), gain(), layout(), line(), prepare() (+9 more)

### Community 80 - "Weather Art & Event Banner"
Cohesion: 0.17
Nodes (17): _diamond(), _fit_size(), _parts(), draw(), _draw(), book(), count(), currents() (+9 more)

### Community 81 - "Road Vines & Route Motion"
Cohesion: 0.19
Nodes (17): bolt_point(), aim_lashes(), _sheet(), catch_at(), draw_bank(), grow(), has_growth(), prepare() (+9 more)

### Community 82 - "Cult Curse Towers"
Cohesion: 0.15
Nodes (20): Алая чума, Воронка, Голод стаи, Жатва бездны, Кровная связь, Лес рук, Луч забвения, Обет молнии (+12 more)

### Community 83 - "Meadow & Epoch Sky"
Cohesion: 0.18
Nodes (15): _ensure_flake_lut(), _frost_batch(), environment(), setup(), weather(), setup(), update(), _clump() (+7 more)

### Community 84 - "Release & Benchmark Scripts"
Cohesion: 0.12
Nodes (14): expect_invalid(), run_bench_once(), bench-battle.sh script, usage(), check-release.sh script, XDG_DATA_HOME, YGG_TEST_PROFILE, godot.sh script (+6 more)

### Community 85 - "Effects Runtime"
Cohesion: 0.16
Nodes (18): _near_electric(), _add_zone(), _tick_mines(), _tick_status(), _tick_transmute(), _tick_zones(), harvest_remaining(), reset() (+10 more)

### Community 86 - "Map Flow Tests"
Cohesion: 0.36
Nodes (18): _count_pressed(), _find_button(), _first_buildable(), _fresh(), _open_picker(), _overlay(), _pick_map(), _pick_mode() (+10 more)

### Community 87 - "Visual Motion Tests"
Cohesion: 0.24
Nodes (18): _alive(), _boot_checks(), _diff_pixels(), _done(), _enemy_snapshot(), _grab(), _modal_clear(), _moved_enemies() (+10 more)

### Community 88 - "Expeditions Catalog Build Tools"
Cohesion: 0.11
Nodes (9): catalog, factions, supplies, vows, assert, {chromium}, c, list (+1 more)

### Community 89 - "Expedition Supply Actions"
Cohesion: 0.19
Nodes (17): enemy_progress_share(), giant_ashes_error(), last_argument_error(), last_argument_preview(), plant_second_tree(), portal_gate_map_excluding(), second_tree_error(), second_tree_preview() (+9 more)

### Community 90 - "Combat Flow & Damage"
Cohesion: 0.12
Nodes (18): _apply_poison(), _beam_power(), _damage(), _emit_shot(), _fire_group(), _has_mod(), _priority_better(), _update_shots() (+10 more)

### Community 91 - "Portal Restore Tests"
Cohesion: 0.29
Nodes (15): _update_enemies(), enemy_position(), portal_endpoints(), portal_preview(), _fail(), _run(), _enemy(), _roundtrip() (+7 more)

### Community 92 - "Reaction & Epoch Art"
Cohesion: 0.22
Nodes (16): draw_enemies(), light(), echo(), surface(), tint(), burrow(), currents(), field() (+8 more)

### Community 93 - "Terrain Layer UI"
Cohesion: 0.19
Nodes (16): _mote_dot(), _mote_table(), _prepare_tile_cmds(), _terrain_data(), append_route(), draw_board(), draw_grid(), draw_marker_end() (+8 more)

### Community 94 - "Tower Growth & Energy"
Cohesion: 0.21
Nodes (16): _arm(), _brace(), _growth(), _prism(), backdrop(), carriage(), gem(), laser() (+8 more)

### Community 95 - "M6 Vfx Test Tests"
Cohesion: 0.16
Nodes (14): _apply_settings_to_audio(), _build_palette(), _cancel_supply_mode(), _shot_visual(), _sync_board_size(), bind(), _apply_settings_to_audio(), _run() (+6 more)

### Community 96 - "Palette Touch Tests"
Cohesion: 0.31
Nodes (16): _board_viewport(), _cell_center(), _reset_view(), _zoom_at(), _cell_center(), _run(), check(), check_idle() (+8 more)

### Community 98 - "Impact Layer UI"
Cohesion: 0.18
Nodes (14): _add_disc_batch(), _add_line_quad(), _add_ring_batch(), draw_arrow_head(), draw_bolt(), draw_fx_primitives(), draw_painted_zones(), draw_shot_marker() (+6 more)

### Community 99 - "Grove UI Tests"
Cohesion: 0.26
Nodes (17): _cleanup(), _find_texture_rect(), _finish(), _frames(), _initialize(), _inside(), _is_painted(), _mk_hud() (+9 more)

### Community 100 - "Nature Tower Effects"
Cohesion: 0.18
Nodes (17): Дикий рост, Золотая роща, Лоза-удавка, Огнецвет, Плодородие, Подлесок, Терновая стена, Угольные корни (+9 more)

### Community 101 - "Reactive UI Screenshot"
Cohesion: 0.21
Nodes (15): Faction Tab Bar, Golden Life Tree Base, Integrity Health Indicator, Laser Card, Materia Resource Counter, Purple Portal Spawn Point, Rocket Launcher Card, Menu, x2 Speed, and Wave Launch Controls (+7 more)

### Community 102 - "Status Effects Catalog"
Cohesion: 0.12
Nodes (17): Горение, Иней, Исцеление, Колючие заросли, Оглушение, Оковы, Проклятие, Резонанс (+9 more)

### Community 103 - "Combos & Balance Probes"
Cohesion: 0.24
Nodes (15): _pool_entries(), _relay(), _try_formation(), available(), canonical(), fire(), formation(), full_price() (+7 more)

### Community 104 - "Hotfix Gameplay Tests"
Cohesion: 0.27
Nodes (13): waves_in_flight(), _play_wave(), _run(), _run_match_for_attacker(), eq(), ok(), test_attacker_event_and_damage_coverage(), test_events_bounded_and_contract() (+5 more)

### Community 105 - "Glade Light & Atlas"
Cohesion: 0.17
Nodes (9): _finish(), prepare(), beam(), begin(), point(), _cel(), _glint(), draw() (+1 more)

### Community 106 - "UI Kit & Status Capture"
Cohesion: 0.21
Nodes (11): _font(), button(), font_body(), font_head(), font_mono(), label(), panel_style(), style_text() (+3 more)

### Community 107 - "World Theme"
Cohesion: 0.24
Nodes (12): _sb(), button_styles(), call_styles(), card_style(), grabber_style(), menu_backing_style(), panel_style(), surface() (+4 more)

### Community 108 - "Spell Effects Sprite Sheet"
Cohesion: 0.12
Nodes (17): Spell Effects Sprite Sheet (4x4 Grid), Acid Bubbles — Green Poison Slime Icon, Cherry Blossom — Pink Sakura Branch Ring Icon, Earth Spikes — Brown Rock Shard Burst Icon, Eldritch Eye — Purple Arcane Eye Sigil Icon, Fire Burst — Fiery Orange Explosion Icon, Ice Nova — Blue Crystal Snowflake Icon, Lightning Burst — Golden Electric Radiance Icon (+9 more)

### Community 109 - "M5 Acceptance Tests"
Cohesion: 0.34
Nodes (15): _advance(), _drop_key(), _fp(), _live_scenario(), _mut(), _run(), _test_malformed_restore_leaves_state_unchanged(), _test_old_save_compat() (+7 more)

### Community 110 - "Battle Audio & Tests"
Cohesion: 0.27
Nodes (13): Audio buses Master → Music/SFX/UI/Ambience, Audio Director (аудио-разработчик Godot 4.x), Battle audio (audio/audio_engine.gd, audio/battle_mix.gd), _first_new(), _ready(), _voices(), collect(), check() (+5 more)

### Community 111 - "OpenCode Game Roles"
Cohesion: 0.15
Nodes (12): Core loop: action → feedback → reward → motivation, Game Designer (гейм-дизайнер), Godot Debugger, Level Designer, TileMapLayer / NavigationRegion and modular level design, Performance Optimizer, Producer, GUT / gdUnit4 deterministic tests (+4 more)

### Community 112 - "Colossus Gameplay Screenshot"
Cohesion: 0.16
Nodes (16): Horizontal Bridge Lane, Colossus Enemy (Mammoth on Bridge), Legion Faction Tab (Легион), Game Controls (Меню, Пауза, x1, Авто. выкл, Оковы R), Golden Tree (Defended Objective), Top HUD Bar, Integrity Resource (Целостность 20/20), Matter Resource (Материя 110) (+8 more)

### Community 113 - "Expedition Bag Tests"
Cohesion: 0.35
Nodes (14): offer_ids(), restore(), _cleanup_all(), _new(), _path(), _resolve_skip(), _round_trip_run(), _run() (+6 more)

### Community 114 - "Roles & Tower Combat"
Cohesion: 0.23
Nodes (10): armour(), cash_out(), laser(), poison(), repeated(), turret(), do_beam(), update_m1_tower() (+2 more)

### Community 115 - "M6 QA Tests"
Cohesion: 0.40
Nodes (15): step(), _build_basic_defense(), _fingerprint(), _run(), _run_waves(), ok(), test_100_waves_bounded(), test_200_waves_no_blowup() (+7 more)

### Community 116 - "Asset Gallery & Tests"
Cohesion: 0.21
Nodes (11): _build(), _ready(), load_count(), missing_ids(), _run(), ok(), test_gallery_builds(), test_manifest_complete() (+3 more)

### Community 117 - "Chronicle System"
Cohesion: 0.23
Nodes (12): campaign(), combo(), faction(), foe(), story(), tower(), check(), run() (+4 more)

### Community 118 - "Placement Layer UI"
Cohesion: 0.24
Nodes (14): draw(), draw_built_portals(), draw_drag_ghost(), draw_gate(), draw_placement(), draw_portal_guidance(), draw_portal_preview(), draw_preview() (+6 more)

### Community 119 - "Onboarding UI & Tests"
Cohesion: 0.25
Nodes (13): _build(), _show_step(), current_index(), finish(), is_open(), next(), signal finished, start() (+5 more)

### Community 121 - "Chrono Tower Effects"
Cohesion: 0.14
Nodes (15): Иггдрасиль · 69 комбинаций (архив), Долг времени, Дуговая печь, Блок «Как сейчас в игре», Лазерная ракета, Ловушка, Обратный луч, Оставить (23) (+7 more)

### Community 122 - "Battle Timeline & Spawn"
Cohesion: 0.13
Nodes (4): signal combined, signal encountered, signal formation_fired, signal wave_launched

### Community 123 - "Talents System"
Cohesion: 0.23
Nodes (12): electric(), spread(), _echo_target(), _infect(), _mirror(), orbit(), repeat_shot(), stock() (+4 more)

### Community 124 - "Talent Traits Tests"
Cohesion: 0.45
Nodes (14): activate(), pulse(), same_route(), support(), _initialize(), board(), check(), foe() (+6 more)

### Community 125 - "Expedition Sim Tests"
Cohesion: 0.37
Nodes (13): expedition_active(), _context(), _final_context(), _run(), _start(), _test_base_and_limits(), _test_faction_filter_and_free_placement(), _test_fragility_and_haste() (+5 more)

### Community 126 - "Wave Generation & Curve"
Cohesion: 0.39
Nodes (14): wave_preview(), _capacity(), _cfg(), _check_campaign_is_smooth(), _check_composition_unchanged(), _check_endless_untouched(), _check_hud_matches_battle(), _check_join_has_no_step() (+6 more)

### Community 127 - "Expedition Supplies Tests"
Cohesion: 0.43
Nodes (13): _add_route(), _context(), _enemy(), _run(), _set_wave(), _sim(), _test_giant_ashes(), _test_history_neutrality_and_release() (+5 more)

### Community 128 - "Architecture Docs"
Cohesion: 0.31
Nodes (14): Chaos Epochs (эпохи Хаоса), Chaos Memory (m2/chaos_memory.gd), Yggdrasil code map (docs/architecture/yggdrasil.md), Epoch rendering (epoch_sky.gd, epoch_ground.gd, epoch_creatures.gd), Expeditions system (expedition/run.gd, rules.gd, store.gd), Game controller and simulation (game.gd, sim.gd, game_base.gd), HUD, menus and input (hud.gd, ui/hud_*.gd, menu/expedition overlays), Match persistence and saves (sim/persistence.gd, m2/save_reader.gd, checkpoint_store.gd) (+6 more)

### Community 129 - "Reduced Effects Screenshot"
Cohesion: 0.19
Nodes (14): Battle Lane Path, Chaos Rift Portal (Purple Spawn Portal), Faction Tabs Row (Легион, Культ, Элементалисты, Хроно, Природа, Алхимики), Golden Tree Goal Landmark, Laser Build Card (Лазер, 30 материи), Legion Faction Tab (Легион, Selected), Mammoth Enemy with Health Bar, Rift Instability Notification (Нестабильность разлома · Они услышали зов.) (+6 more)

### Community 130 - "150 FPS Optimization Plan"
Cohesion: 0.21
Nodes (12): Критерий приёмки 150 FPS, Стенд замера производительности боя, Сценарий «Пять залпов» (five_combos), План оптимизации «Иггдрасиль» до 150 FPS, Этапы оптимизации A–D, Результат 126,84 FPS (7,88 мс) после оптимизаций, Реализованные файлы стенда производительности, Проверка корректности и качества после оптимизаций (+4 more)

### Community 131 - "Menu Embers & Models"
Cohesion: 0.16
Nodes (6): signal closed, signal continue_requested, signal exit_requested, signal expedition_requested, signal new_game_requested, signal onboarding_requested

### Community 132 - "Menu Maps UI"
Cohesion: 0.20
Nodes (13): _apply_cover(), _build_maps(), _maps_module(), _maps_panel_size(), _set_mode(), _start(), _update_preview_text(), select_map() (+5 more)

### Community 133 - "M3 Save Tests"
Cohesion: 0.42
Nodes (12): _cleanup(), _drop(), _expect(), _fail(), _first_buildable(), _new_game(), _run(), _test_background_notification() (+4 more)

### Community 134 - "OpenCode Docs & UI Roles"
Cohesion: 0.19
Nodes (11): Technical Writer, UI/UX Designer, Battle controls (W/R/Space/F/Esc, mouse and touch), Controls reference (docs/controls.md), Mobile version controls (landscape, touch, canvas_items scaling), Yggdrasil documentation index, Android build (minSdk 24, org.towerd.yggdrasil), Godot 4.8 engine (+3 more)

### Community 135 - "Alchemy Tower Effects"
Cohesion: 0.22
Nodes (13): Горючая смесь, Густой туман, Золотой осадок, Кристаллизация, Моровое поветрие, Философский камень, Холодный яд, Горючая смесь (+5 more)

### Community 136 - "Chains Event Gameplay Screenshot"
Cohesion: 0.22
Nodes (13): Chains Ability (Оковы · R), Chaos (Хаос), Curse of Chains (Проклятие оков), Legion Faction (Легион), Reactive Chains Gameplay Screenshot, HUD Controls (Menu, Pause, Speed, Auto, Next Wave), Integrity Health (Целостность 20/20), Enemy Lane and Spawn Portal (+5 more)

### Community 137 - "Discoveries & Journal"
Cohesion: 0.26
Nodes (9): _save(), discover_event(), meet(), unlock(), watch(), texture(), capture(), check() (+1 more)

### Community 138 - "Volley Effects"
Cohesion: 0.24
Nodes (10): contact(), start(), together(), _frozen(), _orbit(), _shell(), _track(), begin() (+2 more)

### Community 139 - "Status Icons Module"
Cohesion: 0.31
Nodes (10): advance_holds(), _draw_crowded_simple(), _init_maps(), _quad(), _quad_uv(), active(), draw(), source() (+2 more)

### Community 140 - "Wave Gen Module"
Cohesion: 0.32
Nodes (12): _available_kinds(), _blend(), _specials_for(), campaign_breather(), campaign_health(), campaign_load(), campaign_test(), health() (+4 more)

### Community 141 - "Evolution Tests"
Cohesion: 0.28
Nodes (9): _make_tower(), label(), paint(), run(), compare(), record(), render(), run() (+1 more)

### Community 142 - "Reactive Tests"
Cohesion: 0.47
Nodes (12): _settle_kill(), connected_tower(), _initialize(), advance(), board(), check(), control(), dense() (+4 more)

### Community 143 - "Combo Energy & Tendril"
Cohesion: 0.32
Nodes (10): _action(), _flow(), _growth(), _material(), begin(), draw(), _add_disc(), draw() (+2 more)

### Community 144 - "HUD Base & Wave Bar"
Cohesion: 0.17
Nodes (9): signal axis_changed, signal axis_cleared, signal expedition_requested, signal match_started, signal normal_game_requested, signal reset_requested, signal supply_use_requested, forecast() (+1 more)

### Community 145 - "Enemy Materials"
Cohesion: 0.22
Nodes (7): _target(), channels(), select_actor(), setup(), render(), run(), verify()

### Community 146 - "Settings Store"
Cohesion: 0.27
Nodes (9): _clamp(), _dir(), apply(), flush(), get_float(), get_int(), rows(), save_file() (+1 more)

### Community 147 - "Player Guide & Code Map"
Cohesion: 0.29
Nodes (12): Combat flow, targeting and damage (sim/combat_flow.gd, m2/tower_combat.gd), Combos (24 normal and 6 great recipes), Tower building, upgrades and linking (sim/tower_build.gd, sim/linking.gd), Autosave and endless wave-group checkpoints, Combo journal: 24 normal and 6 great combos, Elemental interactions (Cold, Electricity, Poison, Fire, Curse), Laser chain (Laser links up to 2.65 cells, shared power), Enemy Merge ability (×4 marker) (+4 more)

### Community 148 - "Expedition Mirror Tests"
Cohesion: 0.41
Nodes (10): _context(), _enemy(), _field(), _ready_tower(), _run(), _test_axis_and_reflection(), _test_no_duplicates_and_no_phantom_economy(), _test_projection_combos_and_links() (+2 more)

### Community 149 - "Main Menu Screen"
Cohesion: 0.25
Nodes (11): Aurora Sky, Snowy Mountains, Waterfalls and River Landscape, Yggdrasil World Tree Background Artwork (glowing golden tree on cliff), Dark-Fantasy Gold-and-Teal Visual Style (ornate gold accents, luminous teal/blue palette), «Выход» (Exit) Menu Button, «Экспедиции» (Expeditions) Menu Button, «Глоссарий» (Glossary) Menu Button, Main Menu Screen — «ИГГДРАСИЛЬ» Title Screen, Ornamental Dark/Gold Menu Panel (left-side UI frame) (+3 more)

### Community 150 - "Enemy Movement"
Cohesion: 0.36
Nodes (9): cleanup_second_tree_holds(), drop_second_tree_hold(), holding_tree(), release_chains(), release_route(), route_len(), settle_kill(), update_enemies() (+1 more)

### Community 151 - "Expedition Overlay Base"
Cohesion: 0.18
Nodes (10): signal continue_requested, signal gift_chosen, signal gift_skipped, signal menu_requested, signal mirror_acknowledged, signal offer_chosen, signal offer_skipped, signal result_acknowledged (+2 more)

### Community 152 - "Grove UI"
Cohesion: 0.33
Nodes (10): _fit(), abs_path(), box(), crest(), exists(), field(), image(), prepared() (+2 more)

### Community 153 - "M6 Menu Tests"
Cohesion: 0.27
Nodes (9): bind(), close(), is_open(), get_bool(), _cleanup(), _run(), ok(), test_overlay_builds_screens() (+1 more)

### Community 154 - "Expedition Route Tests"
Cohesion: 0.36
Nodes (9): _best_cell(), _buy(), _cleanup(), _cleanup_all(), _play_route(), _run(), _score_cell(), _temp() (+1 more)

### Community 155 - "Scenery Fit Tests"
Cohesion: 0.40
Nodes (9): _capture(), _check_map(), _check_scenery(), _content_bbox(), _done(), _inward(), _run(), _settle() (+1 more)

### Community 156 - "Epoch Themes Preview"
Cohesion: 0.42
Nodes (10): Epochs Preview (2x4 epoch theme grid), Autumn Epoch Theme, Purple Dusk Epoch Theme, Forest/Moss Epoch Theme, Golden Epoch Theme, Shared Tower Defense Map Layout, Night Rain Epoch Theme, Spring Epoch Theme (+2 more)

### Community 157 - "Event Page Screenshot"
Cohesion: 0.24
Nodes (9): К оглавлению (Back to Index) Button, Chain Icon for Curse of Shackles, Проклятие оков (Curse of Shackles), Встречено (Encountered) Status Label, События (Events) Screen, Великий шаман (Great Shaman), Event Narrative Description Text, Event Page Navigation (Пред. / 1 / 14 / След.) (+1 more)

### Community 158 - "Crossing System"
Cohesion: 0.42
Nodes (8): between(), cut(), preview(), point(), _initialize(), check(), exercise(), foe()

### Community 159 - "Fauna Motion & Bestiary"
Cohesion: 0.38
Nodes (8): _stamp(), draw(), portrait(), _dust(), gesture(), pose(), regalia(), traces()

### Community 160 - "Menu Journal UI"
Cohesion: 0.20
Nodes (8): _branches(), _journal_page(), _page_icon(), _portrait_mark(), _turn_page(), _page_icon(), _portrait_mark(), _turn_page()

### Community 161 - "HUD Widgets"
Cohesion: 0.38
Nodes (9): controls(), info_panels(), inspector(), menus(), modals(), notices(), readouts(), setup_nodes() (+1 more)

### Community 162 - "Painted UI"
Cohesion: 0.38
Nodes (9): _blit(), abs_path(), box(), exists(), grove(), image(), margins(), prepared() (+1 more)

### Community 163 - "Projectiles Rendering"
Cohesion: 0.49
Nodes (9): _brass(), _ember(), _exhaust(), _icicle(), _quill(), _stamp(), _tracer(), _venom() (+1 more)

### Community 164 - "Shot Layer Rendering"
Cohesion: 0.29
Nodes (5): _flush_sprite_batch(), draw_painted_fx(), draw_shots(), painted_kind(), should_draw_legacy_marker()

### Community 165 - "M6 Audio Tests"
Cohesion: 0.62
Nodes (9): _assert(), _bad(), _init_engine(), _ok(), test_cooldown_throttle(), test_engine_init(), test_play_no_crash(), test_polyphony_and_priority() (+1 more)

### Community 166 - "OpenCode Architecture Roles"
Cohesion: 0.28
Nodes (4): Gameplay Programmer (GDScript), GDScript Reviewer, Autoload (singleton) design, Godot Architect

### Community 167 - "Glossary Modal Screenshot"
Cohesion: 0.25
Nodes (8): Назад (Back), Dwarf Blacksmith Illustration Panel, Комбо (Combo), События (Events), Противники (Opponents), Glossary Screen (Глоссарий), Башни и фракции (Towers and Factions), Вериги (Verigi)

### Community 168 - "Turret Pressure & Solo Sim"
Cohesion: 0.28
Nodes (5): turret_pressure.gd, turret_pressure.gd, _initialize(), Baseline, buy()

### Community 169 - "Hold Sources Tests"
Cohesion: 0.56
Nodes (8): learn_talent(), _initialize(), check(), foe(), skill(), test_healing(), test_overlap(), test_sources()

### Community 170 - "Forest Edges UI"
Cohesion: 0.36
Nodes (8): _build_foliage(), _build_ground(), _glow(), _near_path(), _sheet(), foliage(), ground(), prepare()

### Community 171 - "L10n & Tests"
Cohesion: 0.47
Nodes (7): coverage(), ensure_loaded(), has(), locales(), t(), _ok(), _run_tests()

### Community 172 - "Actor Art Tests"
Cohesion: 0.44
Nodes (7): _art_content(), _func_body(), _measure_row(), _read(), _run(), near(), ok()

### Community 173 - "Expedition Game Tests"
Cohesion: 0.42
Nodes (7): _cleanup(), _cleanup_all(), _drop(), _new_game(), _run(), _temp(), ok()

### Community 174 - "Curse of Chains Concept"
Cohesion: 0.43
Nodes (8): Скованные башни (Chained Towers), Проклятие оков (Curse of Chains), Великий шаман (Great Shaman), Лазер (Laser), Материя (Materia resource), Ракетница (Rocket Launcher), Легион (Legion tribe), Турель (Turret)

### Community 175 - "Colossus Intro Screenshot"
Cohesion: 0.32
Nodes (8): Forest Battlefield, Colossus (Колосс), Colossus Intro Overlay, Faction Tabs and Building Cards Panel, Top HUD Status Bar, Overlapping Summon, Rift Instability (Нестабильность разлома), TD Colossus Intro Screenshot

### Community 176 - "Glossary Screen Screenshot"
Cohesion: 0.25
Nodes (8): Назад (Back Navigation Button), Комбо (Combo), Противники (Enemies), События (Events), Глоссарий — Glossary Screen, Башни и фракции (Towers and Factions), Вериги (Chains), Glowing World Tree Illustration

### Community 177 - "Mirror Relic Artwork"
Cohesion: 0.43
Nodes (8): Warm bronze gradient backdrop, Gold-wreathed eye mirror (mirror-master), Golden branch and leaf wreath, Golden eye / sunburst motif, Pair of golden wings, Ornate handle with leaf emblem, Purple crystal mirror surface, Purple water reflection beneath the eye

### Community 178 - "Tower Bake Optimization"
Cohesion: 0.43
Nodes (6): _draw(), _key(), _px_scale(), _track_sig(), ensure_bakes(), get_baked()

### Community 179 - "Tower Energy Shader"
Cohesion: 0.36
Nodes (4): _partner(), draw(), hue(), sample()

### Community 180 - "Spell Sheet Painter"
Cohesion: 0.39
Nodes (5): stamp(), texture(), render(), run(), slot()

### Community 181 - "Expedition Supplies Icons"
Cohesion: 0.33
Nodes (7): Blue Potion Bottle, Double-Headed Eagle Medallion, Drawstring Supply Pouch, Drinking Horn, Lidded Cracked Clay Pot, Sprouting Acorn, Expedition Supplies Icon Sheet

### Community 182 - "Board Actors & Laser Art"
Cohesion: 0.52
Nodes (6): draw_talent(), hint(), ink(), links(), point(), stream()

### Community 183 - "All Maps Campaign Tests"
Cohesion: 0.52
Nodes (6): _counts(), _initialize(), _upgrade_one(), buy(), play(), spot()

### Community 184 - "Role Probe"
Cohesion: 0.52
Nodes (6): _initialize(), buy(), make_plan(), play(), report(), train()

### Community 185 - "Talents Tests"
Cohesion: 0.57
Nodes (5): add(), capture(), check(), run(), train()

### Community 186 - "APK Build Script"
Cohesion: 0.33
Nodes (5): JAVA_HOME, apk.sh script, XDG_CACHE_HOME, XDG_CONFIG_HOME, XDG_DATA_HOME

### Community 188 - "Expedition Gift Helpers"
Cohesion: 0.33
Nodes (6): _expedition_gift_chosen(), _expedition_gift_skipped(), _rebuild_expedition_overlay(), _expedition_gift_chosen(), _expedition_gift_skipped(), _rebuild_expedition_overlay()

### Community 189 - "Expedition Start Helpers"
Cohesion: 0.33
Nodes (6): _expedition_seed(), _expedition_start(), _next_expedition_id(), _expedition_seed(), _expedition_start(), _next_expedition_id()

### Community 191 - "Ground Climate Tests"
Cohesion: 0.53
Nodes (4): _run(), check(), frame(), state()

### Community 192 - "Combos-69 Module"
Cohesion: 0.40
Nodes (5): Вечная мерзлота, Мёртвая хватка, Остановка времени, Замедление, Остановка времени

### Community 193 - "Reactive Capture"
Cohesion: 0.50
Nodes (3): reactive_capture.gd, run(), snap()

### Community 194 - "Great Shaman Boss Scene"
Cohesion: 0.60
Nodes (5): Великий шаман (Great Shaman boss), Defense lane (central path with enemies and towers), Оковы ability (hotkey R), Разлом (Rift portal), TowerD gameplay screenshot: wave 45/50, Great Shaman boss emerging

### Community 195 - "Legion Tower Shop UI"
Cohesion: 0.60
Nodes (5): Лазер (Laser, 30 материи), Легион (Legion faction tab, selected), Материя (Matter resource, 2381), Ракетница (Rocket launcher, 35 материи), Турель (Turret, 20 материи)

### Community 196 - "Spawn Module"
Cohesion: 0.60
Nodes (3): apply_fork(), spawn_enemy(), update_spawns()

### Community 197 - "Supply Layer UI"
Cohesion: 0.80
Nodes (4): draw_expedition_world(), draw_supply_preview_world(), exp_texture(), route_screen_point()

### Community 198 - "Showcase22 Module"
Cohesion: 0.60
Nodes (3): capture(), duet(), run()

### Community 199 - "Visual 1.1 Check"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 200 - "Visual Menu Capture"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 201 - "Visual Onboarding Capture"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 202 - "Visual Shot Capture"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 203 - "Recipe Bonus Helpers"
Cohesion: 0.50
Nodes (4): _recipe_active_cell(), bonus_reward(), _recipe_active_cell(), bonus_reward()

### Community 205 - "Headless Test Runner"
Cohesion: 0.67
Nodes (3): run_once(), run_headless.sh script, XDG_DATA_HOME

### Community 207 - "Status Onslaught Haste Slow"
Cohesion: 0.67
Nodes (3): Натиск, Ускорение, Замедление

### Community 208 - "Status Echo Unavailable Void"
Cohesion: 0.67
Nodes (3): Отголосок, Петля недоступна, Пустота

## Ambiguous Edges - Review These
- `Level Designer` → `Battle controls (W/R/Space/F/Esc, mouse and touch)`  [AMBIGUOUS]
  .opencode/agents/level-designer.md · relation: conceptually_related_to

## Knowledge Gaps
- **166 isolated node(s):** `JAVA_HOME`, `XDG_CACHE_HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_DATA_HOME` (+161 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 626 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **30 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Комбо Иггдрасиля (текущий справочник)` connect `Living Combos System` to `Chrono Tower Effects`, `Combos & Resale Tests`?**
  _High betweenness centrality (0.036) - this node is a cross-community bridge._
- **What connects `JAVA_HOME`, `XDG_CACHE_HOME`, `XDG_CONFIG_HOME` to the rest of the system?**
  _166 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Chaos System & Tests` be split into smaller, more focused modules?**
  _Cohesion score 0.07280701754385965 - nodes in this community are weakly interconnected._
- **Why does `Иггдрасиль · 69 комбинаций (архив)` connect `Chrono Tower Effects` to `Living Combos System`?**
  _High betweenness centrality (0.035) - this node is a cross-community bridge._
- **Should `HUD Rendering` be split into smaller, more focused modules?**
  _Cohesion score 0.03127506014434643 - nodes in this community are weakly interconnected._
- **Why does `Иггдрасиль · 69 комбинаций (HTML-страница)` connect `Chrono Tower Effects` to `Legion Explosive Towers`?**
  _High betweenness centrality (0.035) - this node is a cross-community bridge._

### Low-confidence Hints
_AMBIGUOUS edges — the extractor was unsure. Verify before acting on these._

- **What is the exact relationship between `Level Designer` and `Battle controls (W/R/Space/F/Esc, mouse and touch)`?**
  _Edge tagged AMBIGUOUS (relation: conceptually_related_to) - confidence is low._