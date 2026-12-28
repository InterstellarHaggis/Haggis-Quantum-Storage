# Haggis Quantum Storage

Store millions of a single item in one building.

If storage loses containment, any contents inside will detonate like a nuclear bomb.

## Usage

- A Quantum converter turns items into phased matter. Only phased matter can enter a Quantum storage, and each one holds a single item type.
- The same converter runs in reverse, turning phased matter back into items.
- With Space Age, phased matter decays five minutes after phasing unless it is held in a powered Quantum storage. Higher quality lasts longer.
- Without Space Age, phased matter does not decay.
- Maintain full power to the Quantum storage to prevent containment decaying and potentially causing a nuclear detonation.
- For circuits there is a hidden combinator in the bottom right corner of the Quantum Storage.

### Quantum Storage and Containment

- From zero containment, a Quantum Storage requires full power for 2.5 minutes to bring to full strength
- From full containment, it takes 10 minutes to reach zero strength and fail.
- Items are not returned when manually removing from map. Decide wisely.
- Items can only be added when containment is at full strength. Removing items, is not affected.

#### Detonation Behaviour

- Manually removing a Quantum storage, with items in, does not result in detonation
- Building destroyed by damage taken, follows same logic as containment failure below.
- If containment fails, with items in storage, detonation occurs
- If containment fails, with nothing in storage, no detonation occurs

## Detailed Stuff

### Power 

#### Quantum Converter

| Quantum Converter | Speed | Power |
|--------|-------|-------|
| Tier 1 | 1.0× | 1 MW |
| Tier 2 | 1.5× | 1.5 MW |
| Tier 3 | 2.0× | 2.25 MW |

#### Quantum Storage

| Stacks stored | Power draw |
|---------------|------------|
| 1 | 500 kW |
| 100 | 1.5 MW |
| 1,000 | 3.7 MW |
| 10,000 | 10.5 MW |

Draw is calculated as 500 kW plus 100 kW × √(excluding first stack). As the number of stacks grow, the power requirements per stack decrease. 

#### Construction costs

| Building | Recipe |
|----------|--------|
| Quantum storage | 40 steel, 16 accumulators, 10 processing units, 2 substations |
| Quantum converter | assembling machine 2, 10 advanced circuits, 10 steel, 4 efficiency modules |

#### Research Costs

| Technology | Cost | Unlocks |
|------------|------|---------|
| Quantum storage | 400 (automation, logistics, chemical) | Quantum storage, Quantum converter |
| Advanced phase conversion | 600 (+ production) | Quantum converter 2 |
| Advanced phase conversion 2 | 1000 (+ utility) | Quantum converter 3 |

