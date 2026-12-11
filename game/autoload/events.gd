extends Node
## Глобальная шина событий (слабая связь между экранами и UI).

signal screen_requested(screen_name: String, params: Dictionary)
signal toast_requested(text: String)

## Игровые события, на которые подписывается UI.
signal enemy_died(enemy: Node)
signal enemy_reached_base(enemy: Node)
signal turret_built(turret: Node)
signal wave_started(wave: int)
signal match_finished(victory: bool)
