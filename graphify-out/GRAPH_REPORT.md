# Graph Report - TowerD  (2026-12-18)

## Corpus Check
- 378 files · ~316,584 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 4476 nodes · 11402 edges · 227 communities (197 shown, 30 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 183 edges (avg confidence: 0.81)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Chaos System & Tests
- HUD Rendering
- Simulation Core & Persistence
- Game Expeditions Flow
- Python CLI & Audio Tools
- Weather & Chaos Memory
- Attack FX & Tests
- Upgrade HUD Tests
- HUD Runtime & Styles
- Battle Routes Tests
- Tower Build & Combat Stats
- HUD Upgrade Panel
- Expedition Supply Actions
- HUD Input & Controls
- HUD Layout
- Board Rules & Portal Tests
- Campaign & Wave Tests
- Link Value Test Tests
- Maps Module
- Actor Art Module
- Combo & Invocation Art
- Expeditions v3 Design
- Link HUD Tests
- Waves & Formations
- Expedition Overlay UI
- Weather Reactions & Adaptations
- HUD Events & Settings
- M6 Combat Test Tests
- M2 HUD Tests
- Expedition Catalog & Supply
- Expedition Run State
- Tower Attack Effects
- M4 HUD Tests
- Audio Engine & Bus Mix
- HUD Mode & Menu Controls
- M2 Integration Tests
- Living Combo Engine
- Road Vines & Route Motion
- Benchmark & Persistence Tests
- World Theme Tests
- Legion Explosive Towers
- M2 Effects Tests
- Hotfix HUD Tests
- Tower Parts & Assembly
- M1.1 Upgrade Tests
- Painted FX & Actors
- Sim Core Tests
- Routes Module
- Painted FX & Tests
- Expedition Model Tests
- Shop Icons Tests
- Placement & Projections
- Wave Gen Module
- Weather Art & Event Banner
- Meadow & Epoch Sky
- M1.1 Auto Link Tests
- Status Bar Test Tests
- Road Texture Tests
- Campaign & Capture Tests
- Reactive Waves Design
- Map Preview UI
- Menu Overlay UI
- M3 Stress Tests
- Upgrade Preview HUD Tests
- Upgrade Preview Tests
- Visual Routes Module
- Expedition Store
- Combos & Balance Probes
- Elementalist Lightning Towers
- Reactive Mode README
- Ritual Gameplay Screenshot
- Expedition Rules
- Portal & Mode Tests
- M1 1 Auto Link Test Tests
- M3 HUD Tests
- Settings Screen UI
- Laser Chain Module
- Cult Curse Towers
- Release & Benchmark Scripts
- Effects Runtime
- Map Flow Tests
- Visual Motion Tests
- Expeditions Catalog Build Tools
- Checkpoint Store Module
- Combat Flow Module
- Sliding Portal Test Tests
- Terrain Layer UI
- Tower Growth Module
- Palette Touch Tests
- Roles & Tower Combat
- Talents System
- Impact Layer UI
- UI Kit & Status Capture
- Grove Ui Test Tests
- Nature Tower Effects
- Reactive UI Screenshot
- Status Effects Catalog
- Weather & Merge Tests
- Combos Test Tests
- Menu Journal UI
- World Theme Module
- Spell Effects Sprite Sheet
- M5 Acceptance Tests
- OpenCode Architecture Roles
- Colossus Gameplay Screenshot
- Expedition Bag Tests
- M1 1 Integration Test Tests
- Asset Gallery & Tests
- Chronicle System
- Placement Layer Module
- M2 Effects Test Harness
- Chrono Tower Effects
- Discoveries Module
- Expedition Sim Tests
- Onboarding UI & Tests
- Expedition Supplies Test Tests
- M6 QA Tests
- Yggdrasil Module
- Reduced Effects Screenshot
- 150 FPS Optimization Plan
- Hud Module
- Poison Link Test Tests
- Hotfix Gameplay Test Tests
- Living World Visuals
- Menu Maps UI
- M3 Save Test Tests
- Player Guide & Code Map
- Alchemy Tower Effects
- Chains Event Gameplay Screenshot
- Battle Audio Test Tests
- Volley Effects
- Status Icons Module
- Evolution Tests
- Reactive Tests
- Actor Art Test Tests
- Combo Energy & Tendril
- HUD Base & Wave Bar
- Enemy Materials
- Settings Store
- Play Module
- Menu Embers & Models
- Expedition Mirror Tests
- Living Combo Test Tests
- Poison Link Tests
- Living Combos System
- Main Menu Screen
- M6 Mode Test Tests
- Menu Journal Module
- Expedition Overlay Base Module
- Grove Ui Module
- M6 Menu Tests
- Expedition Route Tests
- Scenery Fit Tests
- Talent Traits Test Tests
- Epoch Themes Preview
- Event Page Screenshot
- Fauna Motion Module
- HUD Widgets
- Painted Ui Module
- Projectiles Rendering
- M6 Audio Test Tests
- Godot-Architect Module
- Glossary Modal Screenshot
- Turret Pressure & Solo Sim
- Score State Module
- Record Store Module
- Hold Sources Tests
- L10N Module
- Shot Layer Rendering
- Expedition Game Tests
- Curse of Chains Concept
- Colossus Intro Screenshot
- Glossary Screen Screenshot
- Mirror Relic Artwork
- Tower Bake Module
- Tower Energy Module
- Expedition Ui Test Tests
- Spell Sheet Painter
- Expedition Supplies Icons
- Journal Test Tests
- Role Probe
- Talents Test Tests
- APK Build Script
- All Maps Campaign Test Tests
- Combat Atlas Test Tests
- Ground Climate Test Tests
- Tower Probe Module
- Combos-69 Module
- Reactive Capture
- Great Shaman Boss Scene
- Legion Tower Shop UI
- Supply Layer Module
- Showcase22 Module
- Visual 1 1 Check Module
- Visual Onboarding Module
- Visual Sprites Module
- Effects Attack Module
- Headless Test Runner
- Audio-Director Module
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
1. `build()` - 117 edges
2. `new_game()` - 68 edges
3. `step()` - 62 edges
4. `start_wave()` - 61 edges
5. `restore()` - 60 edges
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

## Communities (227 total, 30 thin omitted)

### Community 0 - "Chaos System & Tests"
Cohesion: 0.06
Nodes (99): _absorb(), _can_merge(), _conductor_links(), _configure_fn(), _dist(), _has_fn(), _incubator_child(), _inherit_context() (+91 more)

### Community 1 - "HUD Rendering"
Cohesion: 0.03
Nodes (41): _active_modal(), _board_backdrop(), _board_backdrop_rect(), _chip(), _draw(), _draw_bars(), _draw_board(), _draw_built_portals() (+33 more)

### Community 2 - "Simulation Core & Persistence"
Cohesion: 0.03
Nodes (44): _apply_axis_dict(), _link_adjacent(), _primary_route(), _refresh_extra_routes(), _reset_portals(), _reset_to(), _road_geometry(), _slow_mult() (+36 more)

### Community 3 - "Game Expeditions Flow"
Cohesion: 0.06
Nodes (69): _attach_expedition_sim(), _begin_expedition_battle(), _commit_new_match(), _connect_expedition_ui(), _exit_tree(), _expedition_acknowledge_result(), _expedition_axis_changed(), _expedition_axis_cleared() (+61 more)

### Community 4 - "Python CLI & Audio Tools"
Cohesion: 0.06
Nodes (24): build(), _analyze_run(), _fps(), _fraction(), _frame_recipes(), _load(), main(), _max_buf() (+16 more)

### Community 5 - "Weather & Chaos Memory"
Cohesion: 0.06
Nodes (58): forecast(), leading(), prepare(), record(), resolve(), restore(), sample(), snapshot() (+50 more)

### Community 6 - "Attack FX & Tests"
Cohesion: 0.09
Nodes (59): _shot_fx_primitives(), _shot_ttl_max(), _uses_static_line(), _add(), _base_color(), _c(), _dash_trail(), _disc() (+51 more)

### Community 7 - "Upgrade HUD Tests"
Cohesion: 0.07
Nodes (29): _mk_hud(), _push_click(), _push_drag(), _push_press(), _push_release(), _run(), _stat_buttons(), _tmp_settings() (+21 more)

### Community 8 - "HUD Runtime & Styles"
Cohesion: 0.04
Nodes (61): _c(), _cat_const(), _catalog_factions(), _catalog_script(), _chaos_desc(), _chaos_name(), _factions_source(), _flat() (+53 more)

### Community 9 - "Battle Routes Tests"
Cohesion: 0.09
Nodes (55): ids(), _build_foliage(), _build_ground(), _glow(), _near_path(), _sheet(), foliage(), ground() (+47 more)

### Community 10 - "Tower Build & Combat Stats"
Cohesion: 0.06
Nodes (60): _attack_profile(), _cd_mult(), _damage_at(), _damage_row_value(), _dmg_mult(), _expander_bonus(), _fresh_tower_uid(), _interval_at() (+52 more)

### Community 11 - "HUD Upgrade Panel"
Cohesion: 0.04
Nodes (57): _action_panel_band_height(), _bind_stat_rows(), _clamp_panel_pos(), _confirm_attach(), _cycle_priority(), _do_detach(), _do_sell(), _do_toggle_recipe() (+49 more)

### Community 12 - "Expedition Supply Actions"
Cohesion: 0.05
Nodes (35): plan(), rewind(), enemy_progress_share(), giant_ashes_error(), last_argument_error(), last_argument_preview(), plant_second_tree(), portal_gate_map_excluding() (+27 more)

### Community 13 - "HUD Input & Controls"
Cohesion: 0.05
Nodes (54): _build_message(), _camera_locked(), _clear_selection(), _describe(), _do_build(), _end_palette_drag(), _gui_input(), _handle_tap() (+46 more)

### Community 14 - "HUD Layout"
Cohesion: 0.05
Nodes (51): _center(), _clamp_view(), _enemy_at(), _find_enemy(), _fit_inspector_view(), _inspect_enemy(), _pan_by(), _place_overlays() (+43 more)

### Community 15 - "Board Rules & Portal Tests"
Cohesion: 0.12
Nodes (47): _conflicts(), _is_member(), _is_resonance_member(), _member_component(), _orthogonal(), _portal_window(), _resonance_component(), _sort_cells() (+39 more)

### Community 16 - "Campaign & Wave Tests"
Cohesion: 0.15
Nodes (45): active_count(), active_wave_numbers(), can_start(), checkpoint(), early_start_bonus(), next_wave(), queue_waves(), queued_count() (+37 more)

### Community 17 - "Link Value Test Tests"
Cohesion: 0.08
Nodes (46): _auto_connect(), _gate_view(), _is_better_candidate(), _locked_members(), _nearest_auto_host(), _recipe_valid_for(), attach_error(), _auto_connect() (+38 more)

### Community 18 - "Maps Module"
Cohesion: 0.13
Nodes (40): find(), fork_rule_text(), has(), is_fork(), resolve(), route_for(), routes(), stats() (+32 more)

### Community 19 - "Actor Art Module"
Cohesion: 0.08
Nodes (37): arc_points(), chaos_marker(), ellipse_points(), enemy_body_rect(), enemy_content(), enemy_eye(), enemy_hp_rect(), enemy_rect() (+29 more)

### Community 20 - "Combo & Invocation Art"
Cohesion: 0.13
Nodes (39): draw_talent(), _point(), ink(), light(), thread(), _sync(), draw(), draw_cast() (+31 more)

### Community 21 - "Expeditions v3 Design"
Cohesion: 0.07
Nodes (38): Режим «Экспедиции», Полный набор из девяти вериг за один поход, Экран подготовки экспедиции, Маршрут из пяти боёв, Развилки маршрута экспедиции, Выдача припасов (пять выдач за поход), Дорожный подарок за победу, Вериги (условия похода) (+30 more)

### Community 22 - "Link HUD Tests"
Cohesion: 0.10
Nodes (24): _assert_caption(), _host_with(), _info_lines(), _link_lines(), _mk_hud(), _on_screen(), _run(), _tmp_settings() (+16 more)

### Community 23 - "Waves & Formations"
Cohesion: 0.08
Nodes (42): arrange(), phase(), _after_start(), _clear_wave_state(), _fresh_id(), _launch_wave(), _launchable(), _prep_time() (+34 more)

### Community 24 - "Expedition Overlay UI"
Cohesion: 0.08
Nodes (33): _build_mirror(), _build_replace_confirmation(), _build_result(), _build_route(), _build_setup(), _build_supply(), _clear(), _heading() (+25 more)

### Community 25 - "Weather Reactions & Adaptations"
Cohesion: 0.11
Nodes (38): Лесной пожар, Адаптация врагов к стихиям, Адаптация ко времени, Адаптация к добыче, Адаптация к корням, Адаптация к огню, Адаптация к свету, Адаптация к холоду (+30 more)

### Community 26 - "HUD Events & Settings"
Cohesion: 0.07
Nodes (34): _avoid_notice_overlap(), _begin_event(), _clear_event_banner(), _detect_battle_events(), _ok(), _process(), _refresh_supply_ui(), _setup_nodes() (+26 more)

### Community 27 - "M6 Combat Test Tests"
Cohesion: 0.19
Nodes (36): configure(), _center(), _ensure_portals(), _targets_in_range(), set_target_priority(), target_priority(), toggle_recipe(), _build_resonance() (+28 more)

### Community 28 - "M2 HUD Tests"
Cohesion: 0.09
Nodes (10): _mk_hud(), _run(), eq(), MockSim, ok(), test_constants(), test_input_and_legend(), test_m1_fallback() (+2 more)

### Community 29 - "Expedition Catalog & Supply"
Cohesion: 0.12
Nodes (27): _ensure_loaded(), _fail(), _is_integer(), _require_exact_ids(), _validate_factions(), _validate_legend(), _validate_supplies(), _validate_vows() (+19 more)

### Community 30 - "Expedition Run State"
Cohesion: 0.12
Nodes (30): _canonical_json(), _check_selection(), _decode(), _decode_error(), _fail(), _is_integer(), _json_safe(), _make_offer() (+22 more)

### Community 31 - "Tower Attack Effects"
Cohesion: 0.11
Nodes (33): _attack_fire(), _attack_rocket(), _attack_roots(), _attack_seeds(), _cell_info(), _claim(), _dmg_for(), _dmg_mult_for() (+25 more)

### Community 32 - "M4 HUD Tests"
Cohesion: 0.22
Nodes (32): _backdrop_rect(), _drag_pan(), _fresh(), _mask_for(), _mk_hud_sized(), _mouse_button(), _mouse_motion(), _near_vec() (+24 more)

### Community 33 - "Audio Engine & Bus Mix"
Cohesion: 0.11
Nodes (27): _bus_index(), _create_pool(), _enter_tree(), _find_voice(), _initialize(), _load_raw_wav(), _play(), _ready() (+19 more)

### Community 34 - "HUD Mode & Menu Controls"
Cohesion: 0.07
Nodes (32): _ask_reset(), _cycle_mode(), _do_reset_confirm(), _hide_confirm(), _input(), _menu_continue(), _menu_exit(), _menu_expedition() (+24 more)

### Community 35 - "M2 Integration Tests"
Cohesion: 0.24
Nodes (31): recipe_active(), sell(), upgrade(), _armed(), _enemy(), _noid(), _run(), approx() (+23 more)

### Community 36 - "Living Combo Engine"
Cohesion: 0.16
Nodes (29): capacitor(), distill(), field(), gravity(), sample(), _attached(), _battery(), _break_ice() (+21 more)

### Community 37 - "Road Vines & Route Motion"
Cohesion: 0.14
Nodes (25): aim_lashes(), clear(), near(), register(), prepare(), shade(), _sheet(), catch_at() (+17 more)

### Community 38 - "Benchmark & Persistence Tests"
Cohesion: 0.15
Nodes (29): _apply_scenario(), _battle_checksum(), _canon(), _check_frame_load(), _ci(), _clear_hud_transients(), _collect_environment(), _collect_frame_state() (+21 more)

### Community 39 - "World Theme Tests"
Cohesion: 0.20
Nodes (30): _buttons_in(), _check_layout(), _cleanup(), _click(), _dist(), _find_button(), _find_panel(), _finish() (+22 more)

### Community 40 - "Legion Explosive Towers"
Cohesion: 0.16
Nodes (30): Глубинная ловушка, Грозовая ловушка, Громовая ракета, Звёздная россыпь, Звёздный ливень, Изменить (46), Искровой каскад, Каскад (+22 more)

### Community 41 - "M2 Effects Tests"
Cohesion: 0.28
Nodes (28): attack(), on_hit(), tick(), _new_harness(), _run(), approx(), eq(), ok() (+20 more)

### Community 42 - "Hotfix HUD Tests"
Cohesion: 0.29
Nodes (28): _fresh(), _mk_hud(), _pal_button(), _push_click(), _push_drag(), _push_press(), _push_release(), _run() (+20 more)

### Community 43 - "Tower Parts & Assembly"
Cohesion: 0.14
Nodes (23): _load_sheet(), base(), part(), _draw(), _aperture(), _assembly(), _brew(), _carriage() (+15 more)

### Community 44 - "M1.1 Upgrade Tests"
Cohesion: 0.25
Nodes (27): sell_value(), tower_range(), upgrade_tracks(), _beam_damage(), _link_transfer_loss(), _new_built(), _run(), approx() (+19 more)

### Community 45 - "Painted FX & Actors"
Cohesion: 0.14
Nodes (27): draw_satellite(), _emit_comet(), _emit_lash(), _emit_rocket(), _emit_stream(), _key(), _lash_col(), _lash_reach() (+19 more)

### Community 46 - "Sim Core Tests"
Cohesion: 0.27
Nodes (27): _new(), _run(), approx(), eq(), fill_defense(), ok(), test_all_types(), test_area_range_combo() (+19 more)

### Community 47 - "Routes Module"
Cohesion: 0.09
Nodes (27): _cell_valid(), _e_pos(), _in_bounds(), _is_num(), _portal_candidate_for(), _portal_routes(), _pos_on_route(), _rebuild_portals() (+19 more)

### Community 48 - "Painted FX & Tests"
Cohesion: 0.21
Nodes (26): advance(), draw_list(), _capture(), _digest(), _first(), _hud(), _opaque_ratio(), _run() (+18 more)

### Community 49 - "Expedition Model Tests"
Cohesion: 0.26
Nodes (25): offer_active(), is_blocked(), _advance_to_final_loss(), _choose(), _cleanup(), _cleanup_all(), _equal(), _exercise_full_run() (+17 more)

### Community 50 - "Shop Icons Tests"
Cohesion: 0.21
Nodes (25): _abs(), _all_ids(), _capture_dir(), _capture_frames(), _cfg(), _check_card(), _check_click(), _check_drag() (+17 more)

### Community 51 - "Placement & Projections"
Cohesion: 0.14
Nodes (16): project_cell(), reflect(), between(), cut(), preview(), clear_at(), key(), nearest_road() (+8 more)

### Community 52 - "Wave Gen Module"
Cohesion: 0.20
Nodes (24): _available_kinds(), _blend(), _specials_for(), campaign_breather(), campaign_health(), campaign_load(), campaign_test(), health() (+16 more)

### Community 53 - "Weather Art & Event Banner"
Cohesion: 0.14
Nodes (21): burrow(), currents(), field(), stamp(), tunnel(), _diamond(), _fit_size(), _parts() (+13 more)

### Community 54 - "Meadow & Epoch Sky"
Cohesion: 0.14
Nodes (15): _ensure_flake_lut(), _frost_batch(), environment(), setup(), weather(), setup(), update(), _clump() (+7 more)

### Community 55 - "M1.1 Auto Link Tests"
Cohesion: 0.10
Nodes (8): run(), shot(), _run(), _settle(), _shot(), _run(), _settle(), _shot()

### Community 56 - "Status Bar Test Tests"
Cohesion: 0.16
Nodes (23): _build_styles(), _build_theme(), _load_settings(), _on_vp_resized(), _ready(), _relayout(), _build_styles(), _build_theme() (+15 more)

### Community 57 - "Road Texture Tests"
Cohesion: 0.20
Nodes (22): _scenery_draw(), enemy_death_frame(), enemy_walk_frame(), environment_draw(), rift_draw(), road_draw(), road_key(), road_kind() (+14 more)

### Community 58 - "Campaign & Capture Tests"
Cohesion: 0.13
Nodes (18): campaign_run_test.gd, reactive_campaign.gd, upgrade_pressure.gd, _cheapest_damage_upgrade(), _do_action(), _initialize(), _plan_text(), _purchase_phase() (+10 more)

### Community 59 - "Reactive Waves Design"
Cohesion: 0.11
Nodes (24): Великий шаман, Проклятие оков, effects_attack.gd, Волны и реакции мира, Выводок, Глоссарий событий и комбо, Засада, Караван (+16 more)

### Community 60 - "Map Preview UI"
Cohesion: 0.14
Nodes (14): _cell_rect(), _cell_size(), _center_text(), _draw(), _draw_legend(), _legend_item_width(), _origin(), _recompute_bounds() (+6 more)

### Community 61 - "Menu Overlay UI"
Cohesion: 0.17
Nodes (20): _after_apply(), _apply_bool(), _apply_cover(), _apply_num(), _branches(), _build_maps(), _build_menu(), _build_settings() (+12 more)

### Community 62 - "M3 Stress Tests"
Cohesion: 0.19
Nodes (22): _context_line(), _hash(), _measure(), _percentile(), _print_report(), _roster_summary(), _run(), _scenario() (+14 more)

### Community 63 - "Upgrade Preview HUD Tests"
Cohesion: 0.33
Nodes (22): _btn(), _expected(), _fresh_with(), _mk_hud(), _num(), _on_screen(), _run(), _text() (+14 more)

### Community 64 - "Upgrade Preview Tests"
Cohesion: 0.31
Nodes (22): _arm_fracas(), _fresh_with(), _hit_gap(), _new_built(), _run(), _tick_damage(), approx(), eq() (+14 more)

### Community 65 - "Visual Routes Module"
Cohesion: 0.22
Nodes (22): _boot_checks(), _capture(), _check_on_own_route(), _check_road_coverage(), _colours_in_board(), _done(), _fork_pair(), _grab() (+14 more)

### Community 66 - "Expedition Store"
Cohesion: 0.24
Nodes (22): is_known_supply(), to_dict(), _backup_path(), _decode_profile(), _decode_shell(), _default_profile(), _drop(), _fail() (+14 more)

### Community 67 - "Combos & Balance Probes"
Cohesion: 0.16
Nodes (17): _pool_entries(), _relay(), _try_formation(), available(), canonical(), fire(), formation(), full_price() (+9 more)

### Community 68 - "Elementalist Lightning Towers"
Cohesion: 0.16
Nodes (22): Второе пламя, Грозовой фронт, Иней, Ледяная гроза, Перегрузка, Полярный разряд, Северное сияние, Сердце бури (+14 more)

### Community 69 - "Reactive Mode README"
Cohesion: 0.12
Nodes (22): bench.json, reactions.gd, reactive_test.gd, Десятина, Доход и лимит материи, Колосс, Контроль, Мытник (+14 more)

### Community 70 - "Ritual Gameplay Screenshot"
Cohesion: 0.17
Nodes (22): Переключатель «Авто: выкл» (автоприменение способностей), Баннер-объявление «Из разлома выходит Великий шаман», Линия марша врагов от разлома к корневому барьеру справа, Вкладка фракции «Алхимики», Вкладка фракции «Хроно», Вкладка фракции «Элементалисты», Вкладка фракции «Культ», Вкладка фракции «Легион» (выбрана) (+14 more)

### Community 71 - "Expedition Rules"
Cohesion: 0.22
Nodes (20): error(), _is_integer(), _json_safe(), _valid_id_array(), _valid_string_array(), allows_attach(), allows_combos(), allows_sell() (+12 more)

### Community 72 - "Portal & Mode Tests"
Cohesion: 0.26
Nodes (19): build(), _run(), ok(), test_best_wave_tracks_on_loss(), test_campaign_wins_after_goal(), test_default_mode_is_endless(), test_endless_never_wins(), test_legacy_save_defaults_endless() (+11 more)

### Community 73 - "M1 1 Auto Link Test Tests"
Cohesion: 0.35
Nodes (20): _new(), _run(), approx(), eq(), ok(), test_auto_connect_does_not_change_existing_link(), test_auto_connect_nearest_and_tie_break(), test_auto_connect_on_build_host() (+12 more)

### Community 74 - "M3 HUD Tests"
Cohesion: 0.32
Nodes (20): _fresh(), _h_gap(), _mk_hud(), _mk_hud_sized(), _run(), _tmp_settings(), _within(), eq() (+12 more)

### Community 75 - "Settings Screen UI"
Cohesion: 0.11
Nodes (21): Settings Screen (Настройки), Aim Hover Radius Toggle (Радиус при наведении, On), Back Button (Назад), Camera Controls Section (УПРАВЛЕНИЕ КАМЕРОЙ), Cell Grid Toggle (Сетка клеток, Off), Effects Display Section (ОТОБРАЖЕНИЕ ЭФФЕКТОВ), FPS Counter Toggle (Счётчик кадров, Off), Graphics Section (ГРАФИКА) (+13 more)

### Community 76 - "Laser Chain Module"
Cohesion: 0.19
Nodes (17): _emitter(), _route(), charge(), collect(), gain(), layout(), line(), prepare() (+9 more)

### Community 77 - "Cult Curse Towers"
Cohesion: 0.15
Nodes (20): Алая чума, Воронка, Голод стаи, Жатва бездны, Кровная связь, Лес рук, Луч забвения, Обет молнии (+12 more)

### Community 78 - "Release & Benchmark Scripts"
Cohesion: 0.12
Nodes (14): expect_invalid(), run_bench_once(), bench-battle.sh script, usage(), check-release.sh script, XDG_DATA_HOME, YGG_TEST_PROFILE, godot.sh script (+6 more)

### Community 79 - "Effects Runtime"
Cohesion: 0.16
Nodes (18): _near_electric(), _add_zone(), _tick_mines(), _tick_status(), _tick_transmute(), _tick_zones(), harvest_remaining(), reset() (+10 more)

### Community 80 - "Map Flow Tests"
Cohesion: 0.36
Nodes (18): _count_pressed(), _find_button(), _first_buildable(), _fresh(), _open_picker(), _overlay(), _pick_map(), _pick_mode() (+10 more)

### Community 81 - "Visual Motion Tests"
Cohesion: 0.24
Nodes (18): _alive(), _boot_checks(), _diff_pixels(), _done(), _enemy_snapshot(), _grab(), _modal_clear(), _moved_enemies() (+10 more)

### Community 82 - "Expeditions Catalog Build Tools"
Cohesion: 0.11
Nodes (9): catalog, factions, supplies, vows, assert, {chromium}, c, list (+1 more)

### Community 83 - "Checkpoint Store Module"
Cohesion: 0.17
Nodes (13): _drop(), _ensure_thread(), _worker(), busy(), discard_temp(), request(), take_result(), temp_path() (+5 more)

### Community 84 - "Combat Flow Module"
Cohesion: 0.12
Nodes (18): _apply_poison(), _beam_power(), _damage(), _emit_shot(), _fire_group(), _has_mod(), _priority_better(), _update_shots() (+10 more)

### Community 85 - "Sliding Portal Test Tests"
Cohesion: 0.29
Nodes (15): _update_enemies(), enemy_position(), portal_endpoints(), portal_preview(), _fail(), _run(), _enemy(), _roundtrip() (+7 more)

### Community 86 - "Terrain Layer UI"
Cohesion: 0.19
Nodes (16): _mote_dot(), _mote_table(), _prepare_tile_cmds(), _terrain_data(), append_route(), draw_board(), draw_grid(), draw_marker_end() (+8 more)

### Community 87 - "Tower Growth Module"
Cohesion: 0.21
Nodes (16): _arm(), _brace(), _growth(), _prism(), backdrop(), carriage(), gem(), laser() (+8 more)

### Community 88 - "Palette Touch Tests"
Cohesion: 0.31
Nodes (16): _board_viewport(), _cell_center(), _reset_view(), _zoom_at(), _cell_center(), _run(), check(), check_idle() (+8 more)

### Community 89 - "Roles & Tower Combat"
Cohesion: 0.21
Nodes (15): armour(), cash_out(), electric(), frost(), kindle(), laser(), poison(), repeated() (+7 more)

### Community 90 - "Talents System"
Cohesion: 0.24
Nodes (15): _echo_target(), _infect(), _mirror(), activate(), orbit(), pulse(), repeat_shot(), same_route() (+7 more)

### Community 92 - "Impact Layer UI"
Cohesion: 0.18
Nodes (14): _add_disc_batch(), _add_line_quad(), _add_ring_batch(), draw_arrow_head(), draw_bolt(), draw_fx_primitives(), draw_painted_zones(), draw_shot_marker() (+6 more)

### Community 93 - "UI Kit & Status Capture"
Cohesion: 0.22
Nodes (12): _build(), _font(), button(), font_body(), font_head(), font_mono(), label(), panel_style() (+4 more)

### Community 94 - "Grove Ui Test Tests"
Cohesion: 0.26
Nodes (17): _cleanup(), _find_texture_rect(), _finish(), _frames(), _initialize(), _inside(), _is_painted(), _mk_hud() (+9 more)

### Community 95 - "Nature Tower Effects"
Cohesion: 0.18
Nodes (17): Дикий рост, Золотая роща, Лоза-удавка, Огнецвет, Плодородие, Подлесок, Терновая стена, Угольные корни (+9 more)

### Community 96 - "Reactive UI Screenshot"
Cohesion: 0.21
Nodes (15): Faction Tab Bar, Golden Life Tree Base, Integrity Health Indicator, Laser Card, Materia Resource Counter, Purple Portal Spawn Point, Rocket Launcher Card, Menu, x2 Speed, and Wave Launch Controls (+7 more)

### Community 97 - "Status Effects Catalog"
Cohesion: 0.12
Nodes (17): Горение, Иней, Исцеление, Колючие заросли, Оглушение, Оковы, Проклятие, Резонанс (+9 more)

### Community 98 - "Weather & Merge Tests"
Cohesion: 0.31
Nodes (15): _check_wave_end(), reset(), wave_cfg(), behaviour(), boundaries(), check(), counterplay(), enemy() (+7 more)

### Community 99 - "Combos Test Tests"
Cohesion: 0.18
Nodes (11): _update_spawns(), try_combo(), try_combo(), check(), run(), check(), run(), capture() (+3 more)

### Community 100 - "Menu Journal UI"
Cohesion: 0.17
Nodes (9): _finish(), prepare(), beam(), begin(), point(), _cel(), _glint(), draw() (+1 more)

### Community 101 - "World Theme Module"
Cohesion: 0.24
Nodes (12): _sb(), button_styles(), call_styles(), card_style(), grabber_style(), menu_backing_style(), panel_style(), surface() (+4 more)

### Community 102 - "Spell Effects Sprite Sheet"
Cohesion: 0.12
Nodes (17): Spell Effects Sprite Sheet (4x4 Grid), Acid Bubbles — Green Poison Slime Icon, Cherry Blossom — Pink Sakura Branch Ring Icon, Earth Spikes — Brown Rock Shard Burst Icon, Eldritch Eye — Purple Arcane Eye Sigil Icon, Fire Burst — Fiery Orange Explosion Icon, Ice Nova — Blue Crystal Snowflake Icon, Lightning Burst — Golden Electric Radiance Icon (+9 more)

### Community 103 - "M5 Acceptance Tests"
Cohesion: 0.34
Nodes (15): _advance(), _drop_key(), _fp(), _live_scenario(), _mut(), _run(), _test_malformed_restore_leaves_state_unchanged(), _test_old_save_compat() (+7 more)

### Community 104 - "OpenCode Architecture Roles"
Cohesion: 0.15
Nodes (12): Core loop: action → feedback → reward → motivation, Game Designer (гейм-дизайнер), Godot Debugger, Level Designer, TileMapLayer / NavigationRegion and modular level design, Performance Optimizer, Producer, GUT / gdUnit4 deterministic tests (+4 more)

### Community 105 - "Colossus Gameplay Screenshot"
Cohesion: 0.16
Nodes (16): Horizontal Bridge Lane, Colossus Enemy (Mammoth on Bridge), Legion Faction Tab (Легион), Game Controls (Меню, Пауза, x1, Авто. выкл, Оковы R), Golden Tree (Defended Objective), Top HUD Bar, Integrity Resource (Целостность 20/20), Matter Resource (Материя 110) (+8 more)

### Community 106 - "Expedition Bag Tests"
Cohesion: 0.35
Nodes (14): offer_ids(), restore(), _cleanup_all(), _new(), _path(), _resolve_skip(), _round_trip_run(), _run() (+6 more)

### Community 107 - "M1 1 Integration Test Tests"
Cohesion: 0.37
Nodes (14): special_ready(), upgrade_stat(), _armed(), _run(), approx(), eq(), ok(), test_live_cold_modifier_frost_only() (+6 more)

### Community 108 - "Asset Gallery & Tests"
Cohesion: 0.21
Nodes (11): _build(), _ready(), load_count(), missing_ids(), _run(), ok(), test_gallery_builds(), test_manifest_complete() (+3 more)

### Community 109 - "Chronicle System"
Cohesion: 0.23
Nodes (12): campaign(), combo(), faction(), foe(), story(), tower(), check(), run() (+4 more)

### Community 110 - "Placement Layer Module"
Cohesion: 0.24
Nodes (14): draw(), draw_built_portals(), draw_drag_ghost(), draw_gate(), draw_placement(), draw_portal_guidance(), draw_portal_preview(), draw_preview() (+6 more)

### Community 112 - "Chrono Tower Effects"
Cohesion: 0.14
Nodes (15): Иггдрасиль · 69 комбинаций (архив), Долг времени, Дуговая печь, Блок «Как сейчас в игре», Лазерная ракета, Ловушка, Обратный луч, Оставить (23) (+7 more)

### Community 113 - "Discoveries Module"
Cohesion: 0.24
Nodes (11): _save(), discover_event(), meet(), unlock(), watch(), _initialize(), check(), exercise() (+3 more)

### Community 114 - "Expedition Sim Tests"
Cohesion: 0.37
Nodes (13): expedition_active(), _context(), _final_context(), _run(), _start(), _test_base_and_limits(), _test_faction_filter_and_free_placement(), _test_fragility_and_haste() (+5 more)

### Community 115 - "Onboarding UI & Tests"
Cohesion: 0.26
Nodes (12): _show_step(), current_index(), finish(), is_open(), next(), signal finished, start(), _run() (+4 more)

### Community 116 - "Expedition Supplies Test Tests"
Cohesion: 0.43
Nodes (13): _add_route(), _context(), _enemy(), _run(), _set_wave(), _sim(), _test_giant_ashes(), _test_history_neutrality_and_release() (+5 more)

### Community 117 - "M6 QA Tests"
Cohesion: 0.40
Nodes (14): _build_basic_defense(), _fingerprint(), _run(), _run_waves(), ok(), test_100_waves_bounded(), test_200_waves_no_blowup(), test_300_waves_reaches_and_stable() (+6 more)

### Community 118 - "Yggdrasil Module"
Cohesion: 0.31
Nodes (14): Chaos Epochs (эпохи Хаоса), Chaos Memory (m2/chaos_memory.gd), Yggdrasil code map (docs/architecture/yggdrasil.md), Epoch rendering (epoch_sky.gd, epoch_ground.gd, epoch_creatures.gd), Expeditions system (expedition/run.gd, rules.gd, store.gd), Game controller and simulation (game.gd, sim.gd, game_base.gd), HUD, menus and input (hud.gd, ui/hud_*.gd, menu/expedition overlays), Match persistence and saves (sim/persistence.gd, m2/save_reader.gd, checkpoint_store.gd) (+6 more)

### Community 119 - "Reduced Effects Screenshot"
Cohesion: 0.19
Nodes (14): Battle Lane Path, Chaos Rift Portal (Purple Spawn Portal), Faction Tabs Row (Легион, Культ, Элементалисты, Хроно, Природа, Алхимики), Golden Tree Goal Landmark, Laser Build Card (Лазер, 30 материи), Legion Faction Tab (Легион, Selected), Mammoth Enemy with Health Bar, Rift Instability Notification (Нестабильность разлома · Они услышали зов.) (+6 more)

### Community 120 - "150 FPS Optimization Plan"
Cohesion: 0.21
Nodes (12): Критерий приёмки 150 FPS, Стенд замера производительности боя, Сценарий «Пять залпов» (five_combos), План оптимизации «Иггдрасиль» до 150 FPS, Этапы оптимизации A–D, Результат 126,84 FPS (7,88 мс) после оптимизаций, Реализованные файлы стенда производительности, Проверка корректности и качества после оптимизаций (+4 more)

### Community 121 - "Hud Module"
Cohesion: 0.22
Nodes (12): _apply_settings_to_audio(), _build_palette(), _cancel_supply_mode(), _shot_visual(), _sync_board_size(), bind(), _apply_settings_to_audio(), _run() (+4 more)

### Community 122 - "Poison Link Test Tests"
Cohesion: 0.36
Nodes (12): attach(), detach(), _probe(), _probe_at_dt(), _run(), _run_wave(), _test_dt(), _test_limits_isolated() (+4 more)

### Community 123 - "Hotfix Gameplay Test Tests"
Cohesion: 0.36
Nodes (11): waves_in_flight(), _play_wave(), _run(), _run_match_for_attacker(), eq(), ok(), test_attacker_event_and_damage_coverage(), test_events_bounded_and_contract() (+3 more)

### Community 124 - "Living World Visuals"
Cohesion: 0.24
Nodes (12): _gust(), _mark(), _observe(), ground(), prepare(), rift(), stamp(), tick() (+4 more)

### Community 125 - "Menu Maps UI"
Cohesion: 0.20
Nodes (13): _apply_cover(), _build_maps(), _maps_module(), _maps_panel_size(), _set_mode(), _start(), _update_preview_text(), select_map() (+5 more)

### Community 126 - "M3 Save Test Tests"
Cohesion: 0.42
Nodes (12): _cleanup(), _drop(), _expect(), _fail(), _first_buildable(), _new_game(), _run(), _test_background_notification() (+4 more)

### Community 127 - "Player Guide & Code Map"
Cohesion: 0.19
Nodes (11): Technical Writer, UI/UX Designer, Battle controls (W/R/Space/F/Esc, mouse and touch), Controls reference (docs/controls.md), Mobile version controls (landscape, touch, canvas_items scaling), Yggdrasil documentation index, Android build (minSdk 24, org.towerd.yggdrasil), Godot 4.8 engine (+3 more)

### Community 128 - "Alchemy Tower Effects"
Cohesion: 0.22
Nodes (13): Горючая смесь, Густой туман, Золотой осадок, Кристаллизация, Моровое поветрие, Философский камень, Холодный яд, Горючая смесь (+5 more)

### Community 129 - "Chains Event Gameplay Screenshot"
Cohesion: 0.22
Nodes (13): Chains Ability (Оковы · R), Chaos (Хаос), Curse of Chains (Проклятие оков), Legion Faction (Легион), Reactive Chains Gameplay Screenshot, HUD Controls (Menu, Pause, Speed, Auto, Next Wave), Integrity Health (Целостность 20/20), Enemy Lane and Spawn Portal (+5 more)

### Community 130 - "Battle Audio Test Tests"
Cohesion: 0.36
Nodes (10): _first_new(), _ready(), _voices(), collect(), check(), run(), test_foes(), test_mixer() (+2 more)

### Community 131 - "Volley Effects"
Cohesion: 0.24
Nodes (10): contact(), start(), together(), _frozen(), _orbit(), _shell(), _track(), begin() (+2 more)

### Community 132 - "Status Icons Module"
Cohesion: 0.31
Nodes (10): advance_holds(), _draw_crowded_simple(), _init_maps(), _quad(), _quad_uv(), active(), draw(), source() (+2 more)

### Community 133 - "Evolution Tests"
Cohesion: 0.28
Nodes (9): _make_tower(), label(), paint(), run(), compare(), record(), render(), run() (+1 more)

### Community 134 - "Reactive Tests"
Cohesion: 0.47
Nodes (12): _settle_kill(), connected_tower(), _initialize(), advance(), board(), check(), control(), dense() (+4 more)

### Community 135 - "Actor Art Test Tests"
Cohesion: 0.27
Nodes (9): _enemy_geom(), _resize(), prepare(), towers(), _art_content(), _measure_row(), _run(), near() (+1 more)

### Community 136 - "Combo Energy & Tendril"
Cohesion: 0.32
Nodes (10): _action(), _flow(), _growth(), _material(), begin(), draw(), _add_disc(), draw() (+2 more)

### Community 137 - "HUD Base & Wave Bar"
Cohesion: 0.17
Nodes (9): signal axis_changed, signal axis_cleared, signal expedition_requested, signal match_started, signal normal_game_requested, signal reset_requested, signal supply_use_requested, forecast() (+1 more)

### Community 138 - "Enemy Materials"
Cohesion: 0.22
Nodes (7): _target(), channels(), select_actor(), setup(), render(), run(), verify()

### Community 139 - "Settings Store"
Cohesion: 0.28
Nodes (10): _clamp(), _dir(), apply(), flush(), get_bool(), get_float(), get_int(), load_file() (+2 more)

### Community 140 - "Play Module"
Cohesion: 0.29
Nodes (12): Combat flow, targeting and damage (sim/combat_flow.gd, m2/tower_combat.gd), Combos (24 normal and 6 great recipes), Tower building, upgrades and linking (sim/tower_build.gd, sim/linking.gd), Autosave and endless wave-group checkpoints, Combo journal: 24 normal and 6 great combos, Elemental interactions (Cold, Electricity, Poison, Fire, Curse), Laser chain (Laser links up to 2.65 cells, shared power), Enemy Merge ability (×4 marker) (+4 more)

### Community 141 - "Menu Embers & Models"
Cohesion: 0.18
Nodes (6): signal closed, signal continue_requested, signal exit_requested, signal expedition_requested, signal new_game_requested, signal onboarding_requested

### Community 142 - "Expedition Mirror Tests"
Cohesion: 0.41
Nodes (10): _context(), _enemy(), _field(), _ready_tower(), _run(), _test_axis_and_reflection(), _test_no_duplicates_and_no_phantom_economy(), _test_projection_combos_and_links() (+2 more)

### Community 143 - "Living Combo Test Tests"
Cohesion: 0.59
Nodes (11): _initialize(), cast(), check(), cover(), foe(), test_great(), test_hosts(), test_projectiles() (+3 more)

### Community 145 - "Living Combos System"
Cohesion: 0.18
Nodes (10): combos_test.gd, compact_test.gd, crossing_test.gd, living_combo_test.gd, Взаимодействия без отдельного рецепта, Два берега, Журнал комбо, Правила запуска комбо (+2 more)

### Community 146 - "Main Menu Screen"
Cohesion: 0.25
Nodes (11): Aurora Sky, Snowy Mountains, Waterfalls and River Landscape, Yggdrasil World Tree Background Artwork (glowing golden tree on cliff), Dark-Fantasy Gold-and-Teal Visual Style (ornate gold accents, luminous teal/blue palette), «Выход» (Exit) Menu Button, «Экспедиции» (Expeditions) Menu Button, «Глоссарий» (Glossary) Menu Button, Main Menu Screen — «ИГГДРАСИЛЬ» Title Screen, Ornamental Dark/Gold Menu Panel (left-side UI frame) (+3 more)

### Community 147 - "M6 Mode Test Tests"
Cohesion: 0.36
Nodes (9): upgrade_cost(), upgrade_cost(), _check_attached_pair_resale(), _check_type(), _find_cell(), _refund(), _run(), eq() (+1 more)

### Community 148 - "Menu Journal Module"
Cohesion: 0.20
Nodes (9): _branches(), _journal_page(), _page_icon(), _portrait_mark(), _turn_page(), book(), _page_icon(), _portrait_mark() (+1 more)

### Community 149 - "Expedition Overlay Base Module"
Cohesion: 0.18
Nodes (10): signal continue_requested, signal gift_chosen, signal gift_skipped, signal menu_requested, signal mirror_acknowledged, signal offer_chosen, signal offer_skipped, signal result_acknowledged (+2 more)

### Community 150 - "Grove Ui Module"
Cohesion: 0.33
Nodes (10): _fit(), abs_path(), box(), crest(), exists(), field(), image(), prepared() (+2 more)

### Community 151 - "M6 Menu Tests"
Cohesion: 0.27
Nodes (9): bind(), close(), is_open(), rows(), _cleanup(), _run(), ok(), test_overlay_builds_screens() (+1 more)

### Community 152 - "Expedition Route Tests"
Cohesion: 0.36
Nodes (9): _best_cell(), _buy(), _cleanup(), _cleanup_all(), _play_route(), _run(), _score_cell(), _temp() (+1 more)

### Community 153 - "Scenery Fit Tests"
Cohesion: 0.40
Nodes (9): _capture(), _check_map(), _check_scenery(), _content_bbox(), _done(), _inward(), _run(), _settle() (+1 more)

### Community 154 - "Talent Traits Test Tests"
Cohesion: 0.64
Nodes (10): _initialize(), board(), check(), foe(), test_chrono(), test_grove(), test_ice_and_spores(), test_mirrors() (+2 more)

### Community 155 - "Epoch Themes Preview"
Cohesion: 0.42
Nodes (10): Epochs Preview (2x4 epoch theme grid), Autumn Epoch Theme, Purple Dusk Epoch Theme, Forest/Moss Epoch Theme, Golden Epoch Theme, Shared Tower Defense Map Layout, Night Rain Epoch Theme, Spring Epoch Theme (+2 more)

### Community 156 - "Event Page Screenshot"
Cohesion: 0.24
Nodes (9): К оглавлению (Back to Index) Button, Chain Icon for Curse of Shackles, Проклятие оков (Curse of Shackles), Встречено (Encountered) Status Label, События (Events) Screen, Великий шаман (Great Shaman), Event Narrative Description Text, Event Page Navigation (Пред. / 1 / 14 / След.) (+1 more)

### Community 157 - "Fauna Motion Module"
Cohesion: 0.38
Nodes (8): _stamp(), draw(), portrait(), _dust(), gesture(), pose(), regalia(), traces()

### Community 158 - "HUD Widgets"
Cohesion: 0.38
Nodes (9): controls(), info_panels(), inspector(), menus(), modals(), notices(), readouts(), setup_nodes() (+1 more)

### Community 159 - "Painted Ui Module"
Cohesion: 0.38
Nodes (9): _blit(), abs_path(), box(), exists(), grove(), image(), margins(), prepared() (+1 more)

### Community 160 - "Projectiles Rendering"
Cohesion: 0.49
Nodes (9): _brass(), _ember(), _exhaust(), _icicle(), _quill(), _stamp(), _tracer(), _venom() (+1 more)

### Community 161 - "M6 Audio Test Tests"
Cohesion: 0.62
Nodes (9): _assert(), _bad(), _init_engine(), _ok(), test_cooldown_throttle(), test_engine_init(), test_play_no_crash(), test_polyphony_and_priority() (+1 more)

### Community 162 - "Godot-Architect Module"
Cohesion: 0.28
Nodes (4): Gameplay Programmer (GDScript), GDScript Reviewer, Autoload (singleton) design, Godot Architect

### Community 163 - "Glossary Modal Screenshot"
Cohesion: 0.25
Nodes (8): Назад (Back), Dwarf Blacksmith Illustration Panel, Комбо (Combo), События (Events), Противники (Opponents), Glossary Screen (Глоссарий), Башни и фракции (Towers and Factions), Вериги (Verigi)

### Community 164 - "Turret Pressure & Solo Sim"
Cohesion: 0.28
Nodes (5): turret_pressure.gd, turret_pressure.gd, _initialize(), Baseline, buy()

### Community 165 - "Score State Module"
Cohesion: 0.22
Nodes (7): mix_battle(), start_score(), mix(), setup(), stop(), select(), _process()

### Community 166 - "Record Store Module"
Cohesion: 0.39
Nodes (6): best_wave(), record(), save_file(), _clean(), _run(), ok()

### Community 167 - "Hold Sources Tests"
Cohesion: 0.56
Nodes (8): learn_talent(), _initialize(), check(), foe(), skill(), test_healing(), test_overlap(), test_sources()

### Community 168 - "L10N Module"
Cohesion: 0.47
Nodes (7): coverage(), ensure_loaded(), has(), locales(), t(), _ok(), _run_tests()

### Community 169 - "Shot Layer Rendering"
Cohesion: 0.31
Nodes (4): draw_painted_fx(), draw_shots(), painted_kind(), should_draw_legacy_marker()

### Community 170 - "Expedition Game Tests"
Cohesion: 0.42
Nodes (7): _cleanup(), _cleanup_all(), _drop(), _new_game(), _run(), _temp(), ok()

### Community 171 - "Curse of Chains Concept"
Cohesion: 0.43
Nodes (8): Скованные башни (Chained Towers), Проклятие оков (Curse of Chains), Великий шаман (Great Shaman), Лазер (Laser), Материя (Materia resource), Ракетница (Rocket Launcher), Легион (Legion tribe), Турель (Turret)

### Community 172 - "Colossus Intro Screenshot"
Cohesion: 0.32
Nodes (8): Forest Battlefield, Colossus (Колосс), Colossus Intro Overlay, Faction Tabs and Building Cards Panel, Top HUD Status Bar, Overlapping Summon, Rift Instability (Нестабильность разлома), TD Colossus Intro Screenshot

### Community 173 - "Glossary Screen Screenshot"
Cohesion: 0.25
Nodes (8): Назад (Back Navigation Button), Комбо (Combo), Противники (Enemies), События (Events), Глоссарий — Glossary Screen, Башни и фракции (Towers and Factions), Вериги (Chains), Glowing World Tree Illustration

### Community 174 - "Mirror Relic Artwork"
Cohesion: 0.43
Nodes (8): Warm bronze gradient backdrop, Gold-wreathed eye mirror (mirror-master), Golden branch and leaf wreath, Golden eye / sunburst motif, Pair of golden wings, Ornate handle with leaf emblem, Purple crystal mirror surface, Purple water reflection beneath the eye

### Community 175 - "Tower Bake Module"
Cohesion: 0.43
Nodes (6): _draw(), _key(), _px_scale(), _track_sig(), ensure_bakes(), get_baked()

### Community 176 - "Tower Energy Module"
Cohesion: 0.36
Nodes (4): _partner(), draw(), hue(), sample()

### Community 177 - "Expedition Ui Test Tests"
Cohesion: 0.43
Nodes (6): _cleanup_all(), _find_button(), _path(), _run(), ok(), seed_uid_text()

### Community 178 - "Spell Sheet Painter"
Cohesion: 0.39
Nodes (5): stamp(), texture(), render(), run(), slot()

### Community 179 - "Expedition Supplies Icons"
Cohesion: 0.33
Nodes (7): Blue Potion Bottle, Double-Headed Eagle Medallion, Drawstring Supply Pouch, Drinking Horn, Lidded Cracked Clay Pot, Sprouting Acorn, Expedition Supplies Icon Sheet

### Community 180 - "Journal Test Tests"
Cohesion: 0.43
Nodes (4): texture(), capture(), check(), run()

### Community 181 - "Role Probe"
Cohesion: 0.52
Nodes (6): _initialize(), buy(), make_plan(), play(), report(), train()

### Community 182 - "Talents Test Tests"
Cohesion: 0.57
Nodes (5): add(), capture(), check(), run(), train()

### Community 183 - "APK Build Script"
Cohesion: 0.33
Nodes (5): JAVA_HOME, apk.sh script, XDG_CACHE_HOME, XDG_CONFIG_HOME, XDG_DATA_HOME

### Community 184 - "All Maps Campaign Test Tests"
Cohesion: 0.53
Nodes (5): _counts(), _initialize(), _upgrade_one(), buy(), spot()

### Community 186 - "Ground Climate Test Tests"
Cohesion: 0.53
Nodes (4): _run(), check(), frame(), state()

### Community 188 - "Combos-69 Module"
Cohesion: 0.40
Nodes (5): Вечная мерзлота, Мёртвая хватка, Остановка времени, Замедление, Остановка времени

### Community 189 - "Reactive Capture"
Cohesion: 0.50
Nodes (3): reactive_capture.gd, run(), snap()

### Community 190 - "Great Shaman Boss Scene"
Cohesion: 0.60
Nodes (5): Великий шаман (Great Shaman boss), Defense lane (central path with enemies and towers), Оковы ability (hotkey R), Разлом (Rift portal), TowerD gameplay screenshot: wave 45/50, Great Shaman boss emerging

### Community 191 - "Legion Tower Shop UI"
Cohesion: 0.60
Nodes (5): Лазер (Laser, 30 материи), Легион (Legion faction tab, selected), Материя (Matter resource, 2381), Ракетница (Rocket launcher, 35 материи), Турель (Turret, 20 материи)

### Community 192 - "Supply Layer Module"
Cohesion: 0.80
Nodes (4): draw_expedition_world(), draw_supply_preview_world(), exp_texture(), route_screen_point()

### Community 193 - "Showcase22 Module"
Cohesion: 0.60
Nodes (3): capture(), duet(), run()

### Community 194 - "Visual 1 1 Check Module"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 195 - "Visual Onboarding Module"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 196 - "Visual Sprites Module"
Cohesion: 0.60
Nodes (3): _run(), _settle(), _shot()

### Community 197 - "Effects Attack Module"
Cohesion: 0.50
Nodes (4): _recipe_active_cell(), bonus_reward(), _recipe_active_cell(), bonus_reward()

### Community 198 - "Headless Test Runner"
Cohesion: 0.67
Nodes (3): run_once(), run_headless.sh script, XDG_DATA_HOME

### Community 199 - "Audio-Director Module"
Cohesion: 1.00
Nodes (3): Audio buses Master → Music/SFX/UI/Ambience, Audio Director (аудио-разработчик Godot 4.x), Battle audio (audio/audio_engine.gd, audio/battle_mix.gd)

### Community 201 - "Status Onslaught Haste Slow"
Cohesion: 0.67
Nodes (3): Натиск, Ускорение, Замедление

### Community 202 - "Status Echo Unavailable Void"
Cohesion: 0.67
Nodes (3): Отголосок, Петля недоступна, Пустота

## Ambiguous Edges - Review These
- `Level Designer` → `Battle controls (W/R/Space/F/Esc, mouse and touch)`  [AMBIGUOUS]
  .opencode/agents/level-designer.md · relation: conceptually_related_to

## Knowledge Gaps
- **166 isolated node(s):** `JAVA_HOME`, `XDG_CACHE_HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_DATA_HOME` (+161 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 634 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **30 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Комбо Иггдрасиля (текущий справочник)` connect `Living Combos System` to `Chrono Tower Effects`?**
  _High betweenness centrality (0.036) - this node is a cross-community bridge._
- **What connects `JAVA_HOME`, `XDG_CACHE_HOME`, `XDG_CONFIG_HOME` to the rest of the system?**
  _166 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Chaos System & Tests` be split into smaller, more focused modules?**
  _Cohesion score 0.061050875729774814 - nodes in this community are weakly interconnected._
- **Why does `Иггдрасиль · 69 комбинаций (архив)` connect `Chrono Tower Effects` to `Living Combos System`?**
  _High betweenness centrality (0.035) - this node is a cross-community bridge._
- **Should `HUD Rendering` be split into smaller, more focused modules?**
  _Cohesion score 0.03089887640449438 - nodes in this community are weakly interconnected._
- **Why does `Иггдрасиль · 69 комбинаций (HTML-страница)` connect `Chrono Tower Effects` to `Legion Explosive Towers`?**
  _High betweenness centrality (0.034) - this node is a cross-community bridge._

### Low-confidence Hints
_AMBIGUOUS edges — the extractor was unsure. Verify before acting on these._

- **What is the exact relationship between `Level Designer` and `Battle controls (W/R/Space/F/Esc, mouse and touch)`?**
  _Edge tagged AMBIGUOUS (relation: conceptually_related_to) - confidence is low._