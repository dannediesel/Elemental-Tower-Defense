# Support items: playable sketch

The experiment gives the player two ways to invest in a position: strengthen a
cluster of towers permanently, or hold enemies in a chosen damage area temporarily.
Both items use the same free placement preview as towers, with their effect radius
visible before buying. They may sit on the road because they do not obstruct it.

| Item | Role | Tradeoff |
| --- | --- | --- |
| Ember Beacon | Boost nearby towers' damage and burns by 25% | 120 G; 150-unit aura; overlapping auras never stack |
| Frost Snare | Hold a group inside an Earth target or Fire kill zone | 65 G; three bursts; 60% slow for 3 seconds; 5-second reload |

```mermaid
flowchart LR
    Beacon[Ember Beacon] -->|+25% damage| Earth[Earth tower]
    Beacon -->|+25% damage and burn| Fire[Fire tower]
    Earth -->|Aimed shockwaves| Zone[Chosen stretch of road]
    Fire -->|Attacks and burns| Zone
    Snare[Frost Snare] -->|Slows groups| Zone
    Air[Air tower] -->|Pushes escaped enemies back| Zone
```

Select a support with **7** or **8**, then click a location. Click it again to
inspect its aura or remaining charges and sell it. A used Snare refunds only the
unused fraction of its cost. A spent Snare disappears; a Beacon lasts until sold.

For playtesting, compare upgrading a tower with buying a Beacon beside two or
three towers, and compare a Snare with saving for Ice. Costs and radius are initial
tuning values. Endless waves keep gaining health after army size and speed reach
their caps, so support items buy time without creating a permanent win condition.
