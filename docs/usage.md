<h1 align="center">Usage</h1>

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/cargo-drone-icon.png" width="32"> Cargo drone

The easiest way to imagine the Cargo drone is as a Logistic robot, picking up items from a provider and then dropping it off at a requester. But instead of chests, they go to mooring towers. And unlike robots where the chests must be connected by Roboports, mooring towers work over the entire surface.

Another difference is the source of fuel. Cargo drones need fuel like a Car. This can be given manually, but to make it work autonomously it needs access to a Refueler mooring. Once drones run low enough on fuel, they will seek out the nearest available Refueler.

If drones don't have a task, they will seek out available depots where they will await further tasks.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/provider-mooring-icon.png" width="32"> <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/requester-mooring-icon.png" width="32"> <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/refueler-mooring-icon.png" width="32"> Moorings

The moorings are what allows you to insert into or take items out of drones.
They don't have an inventory of their own, instead when a drone docks with a mooring, inserters interacting with the mooring will access the drone's inventory.

### Name
The name of any mooring can be changed to any string you want. There is a limit of 144 bytes where each normal character takes up 1 byte. Icons take up more bytes as they are represented like this: "[item=iron-plate]", which in this example is 17 bytes long.

The name is not used in any logic, but is there purely to help you organize and keep track of what is where.

### Drone limit
You can set a limit of incoming drones to any mooring by setting it in its menu or by sending the mooring a signal.

For Signals:
- Any value greater than 0 will set the limit to that value
- Any value less than or equal to 0 will stop new drones from heading towards it

Note that drones already tasked with going to a mooring will not stop or change task if the mooring is now above its limit.

### Priority
You can set any mooring's priority to a number between 0 and 255 (inclusive) by setting it in its menu or by sending the mooring a signal. Moorings with a higher priority signal will be targeted first by drones.

For Signals:
- The value will be clamped between 0 and 255

Note that drones already tasked with going to a mooring will not change target if there's a new mooring with higher priority.

### Channel
Provider and Requester moorings can be split into separate logistic channels, so that several independent networks can share the same surface without mixing items.

A channel works like a radio frequency: it is a **signal plus a value**. In the mooring window, pick any signal in the **Channel** row and write a number in the box next to it (the cursor jumps there right after picking the signal), for example [virtual-signal=signal-A] `3`. There is no limit on how many channels you can have.

A drone only picks up from a Provider for a Requester when both moorings are on exactly the same channel: same signal and same value. `A 3` and `A 4` are different channels, and so are `A 3` and `B 3`.

Moorings with no signal selected are on the default channel, so existing setups keep working as before until you assign channels.

For Signals:
- Enable **Channel value from circuit** in the circuit settings to take the value from the circuit network: while the channel signal you picked arrives with a value other than 0, that value is used; otherwise the value written in the mooring window is used. The signal itself is always chosen in the mooring window
- Virtual signals are recommended for channels, since item signals sent to a mooring are also read as provided or requested items

Drones that are idle with leftover cargo only deliver it to Requesters on the channel the cargo was loaded from.

### Drone channel (route affinity)
Each drone can also have its own channel, to keep a group of drones on one route. Open the drone and use the **Channel** row in the panel next to its window: pick a signal and write a value, the same way as on moorings.

- A drone with a channel only takes deliveries between a Provider and a Requester on exactly that channel. It ignores moorings on other channels and moorings with no channel.
- A drone with no signal selected takes any delivery, as before, so existing drones keep working until you assign channels.
- Idle drones with leftover cargo only go to Requesters on their own channel.
- A delivery that no idle drone can take is skipped, so it does not hold up deliveries on other channels.
- The channel is kept while the drone exists; a drone that is picked up and placed again starts with no channel.
- Other mods can read and set it through the remote interface `cargo-drone-channels` (`set_drone_channel(drone, signal_id, value)`, `get_drone_channel(drone)`, `get_drone_channel_key(drone)`).

### Inventory targeting
You can set which inventory each tile of the mooring should target. This is primarily intended for removing burnt results, but can be used to add or remove fuel or burnt results from drones at any mooring.

> [!WARNING]
> Mirroring moorings when pasting them will not mirror the inventory targets inside the mooring. But it is possible to mirror them once they have been placed.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/provider-mooring-icon.png" width="32"> Provider mooring

Provider moorings works similar to Provider chests, making items available to be picked up by drones. To tell it what items are available, continuously send it a circuit signal with all the items and their quantity.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/requester-mooring-icon.png" width="32"> Requester mooring

Requester moorings works similar to Requester chests, but since it doesn't have an inventory, it doesn't make sense to set requests the same way. To make requests continuously send it a circuit signal with all the requested items and their quantity.

### Request mode
The Requester has 4 request modes. These are used to set the minimum amount of items that must be delivered in a single request. If no single Provider has enough items to fullfill a request, no drone will be tasked.

This can be used to stop multiple drones being assigned tasks to pickup single items as they become available at providers.

| Mode | Minimum item requested              |
|------|-------------------------------------|
|Any   |No minimum, will pickup any amount   |
|Stack |All requests are for full stacks only. Note that requests are rounded up, so if the Requester has a signal for 101 Iron plates, it will try to request 200 Iron plates|
|Fuzzy |Sets the minimum to either a stack or the exact amount requested, whichever is smaller|
|Full  |Sets the minimum to a drone's inventory capacity. Note that requests are not rounded up, no request will be made until there's a request big enough to fill up a drone's inventory.|

### Stuck inserters
When a drone undocks, inserters that were still swinging an item towards it used to keep that item in their hand. If the next drone carried a different cargo, the inserter could never drop it and the mooring was blocked.

Now, when a drone undocks, items still held by inserters dropping into the mooring are returned to the chest they were taken from (or, if that is not possible, finished into the departing drone). Inserters already stuck in older saves are released when the next drone docks. This can be turned off with the map setting *Release inserters stuck at moorings*.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/refueler-mooring-icon.png" width="32"> Refueler mooring

Refueler moorings is where drones will head to when they run low on fuel. Once the drone is fully fueled, it will return to whatever it was doing.

If the docked drone has any burnt results in it, it will also wait for those items to be removed before leaving. This is only relevant if burnt results has been enabled in the mod settings.

A Refueler can also have a **Channel** (signal plus value), set in its window like on Providers and Requesters, to keep each fleet refueling in its own zone:

- A drone refuels at Refuelers on its own channel, even when another Refueler is closer. A drone with no channel refuels at Refuelers with no channel.
- If there is no Refueler of its channel on the surface, a drone with a channel uses Refuelers with no channel. A drone with no channel uses any Refueler when there is none without a channel.
- A drone with a channel never uses a Refueler of another channel. If it needs fuel and has nowhere to go, an alert is shown.
- If Refuelers of its group exist but are all at their drone limit, the drone waits for one to free up, as before.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/depot-icon.png" width="32"> Depot

Depots act as a gathering point for drones with no task. This can be used to reduce delivery times since drones closest to the Provider will be preferred when assigning tasks.

Drones will try to spread themselves evenly amongst the depots with the highest priority.

### Name
The name of any depot can be changed to any string you want. There is a limit of 144 bytes where each normal character takes up 1 byte. Icons take up more bytes as they are represented like this: "[item=iron-plate]", which in this example is 17 bytes long.

The name is not used in any logic, but is there purely to help you organize and keep track of what is where.

### Drone limit
You can set a limit of incoming and parked drones to any depot by setting it in its menu or by sending the depot a signal.

For Signals:
- Any value greater than 0 will set the limit to that value
- Any value less than or equal to 0 will stop new drones from heading towards it

Note that drones already tasked with going to a depot will not stop or change depot if the depot is now above its limit.

### Priority
Drones will always target depots with the highest priority. So if there's a depot with a priority of 60, drones will target it over any depot with a priority lower than 60. This means that if a depot does not have a drone limit set, no depot with a lower priority will ever be targeted by a drone.

You can set a depot's priority to a number between 0 and 255 (inclusive) by setting it in its menu or by sending the depot a signal. Depots with a higher priority signal will be targeted first by drones.

For Signals:
- The value will be clamped between 0 and 255

Note that drones already tasked with going to a depot will not change target if there's a new depot with higher priority.

### Channel
A Depot can also have a **Channel** (signal plus value), set in its window like on moorings, so each fleet waits inside its own zone:

- An idle drone parks at Depots on its own channel. A drone with no channel parks at Depots with no channel.
- If there is no Depot of its channel on the surface, a drone with a channel uses Depots with no channel; if there is none either, it stays where it is. A drone with no channel uses any Depot when there is none without a channel.
- A drone with a channel never parks at a Depot of another channel.
- If you change the channel of a Depot or of a drone, parked drones whose Depot no longer matches leave it and go to the Depot they belong to (if there is none, they stay idle where they are). A drone moves at most once every 5 seconds for this, so a channel driven by the circuit network cannot make it bounce.
- A drone on its way to a Refueler that stops matching its channel changes course; a docked drone finishes refueling first.

## <img src="https://raw.githubusercontent.com/Devilhar/factorio-cargo-drones/refs/heads/main/images/deployer-icon.png" width="32"> Deployer

Deployers can automatically deploy new drones when needed. This is done by inserting drones as items into the deployer, this will automatically prepare the drone. Once the drone is prepared it needs to be fuelled before it will be released, this is done by inserting the fuel into the deployer. When the drone has a full fuel inventory, the deployer can autonomously release it.

> [!NOTE]
> Due to technical limitations, items must be inserted either via inserter or loader. It is not possible to do it via the menu.

By default drones are only released if there are no drones without a task. This can be changed to always be released in the deployer.

### Total drone limit
To stop an endless amount of drones from causing lag, there's a limit on the total amount of drones that are allowed on the surface of the deployer. This limit is set per deployer. Drones are only released if the amount of drones on the surface is less than the deployer's total drone limit.

You can set the total drone limit for any deployer by setting it in its menu or by sending the deployer a signal.

For Signals:
- Any value greater than 0 will set the total limit to that value
- Any value less than or equal to 0 will stop new drones from being released by that deployer

### Drone statistics
Deployers keep track of two drone counts used in its logic. These can be outputted by the deployer via circuit signals.

#### Total drone count
- The amount of drones on the surface of the deployer. Includes any drone currently being released.

#### Available drone count
- The amount of drones on the surface of the deployer that does not have a task assigned to them. Includes any drone currently being released.
