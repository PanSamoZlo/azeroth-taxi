# TaxiLink - a bridge between taxi addons (proposal, v1)

A small open protocol so Voidtaxi and Azeroth Taxi (or any other taxi addon) can pass overflow riders to
each other, bound by ruleset. Each addon keeps its own rider flow, prices, ranks and crew. The bridge only
answers two questions: "who serves this stop right now?" and "can you take this rider?".

## Rules it keeps

- **Hidden addon messages only.** Nothing is posted in chat, nothing is sent by itself on a rider's
  behalf: a request (`O`) goes out only from the rider's own click.
- **Bound by ruleset.** Every message carries the ruleset key (`GetRealmID()` + faction, e.g. `r93.H`).
  Custom channels reach every ruleset of the region, so anything from another ruleset is dropped on arrival.
- **Each provider speaks only for itself.** A stop list (`S`) counts only when the sender is its handler.
- **No rider data on the channel.** Riders appear only in a whisper to the one provider they asked.
- **Nothing is shared beyond the request.** No ranks, reputation, earnings or rider history cross the bridge.

## Messages

Prefix `TaxiLink`, fields joined by `~`, 250 bytes at most. Channel `TaxiLinkNet`, kept out of chat windows.

| Type | Where | Shape | Meaning |
|---|---|---|---|
| `S` | channel, every 60 s while serving | `TL1~S~<rk>~<handler>~<addon>~<stop>[,<stop>...]` | Stops I serve now. `stop = id:name:map:x:y:kind:price:state:wait` (x, y in thousandths, kind `s`/`p`, price in copper, state `o` open / `b` busy / `f` full, wait in seconds). `-` = I stopped serving. |
| `O` | whisper to the handler | `TL1~O~<rk>~<rid>~<stopId>~<size>~<maxPrice>` | A rider (the sender) asks for one of your stops; `size` = riders in his group. |
| `K` | whisper back | `TL1~K~<rk>~<rid>~<state>~<note>` | `ok` / `queued` / `invited` / `full` / `no`, plus a line to show the rider. |
| `F` | channel | `TL1~F~<rk>~<kind>~<copper>` | The lowest fare this provider agrees to show (the price floor). |

Stops are matched by map id and position (within ~4% of the map), so each addon keeps its own stop ids.

## How each side plugs in

```lua
-- 1. ship TaxiLink.lua in your addon (the newest copy loaded wins)
local link = TaxiLink:New("Voidtaxi", {
    onRequest = function(rider, req)            -- a rider from another addon asks for your stop
        -- put him on your board like a normal booking, then answer:
        link:Answer(rider, req.rid, "queued", "Voidtaxi: you are #3 in line, invite in about 90 s.")
    end,
    onAnswer = function(provider, rid, state, note) end,   -- your rider got an answer from a partner
    onFloor  = function(sender, kind, copper) end,
})

-- 2. as a provider: the stops your summoners serve right now (call when it changes; repeats every 60 s)
link:Publish({ { id = "sm", name = "Scarlet Monastery", map = 1420, x = 0.826, y = 0.338,
                 kind = "summon", price = 30000, state = "o", wait = 60 } })

-- 3. as a rider (from his click): the nearest partner stop to where he wants to go
local stop, handler = link:Near(1420, 0.826, 0.338, true)
if stop then link:Request(handler, stop.id, 1, stop.price) end
```

`AzerothTaxi_Bridge.lua` is the full Azeroth Taxi side (about 150 lines): our warlock hosts publish their
stop, partner riders join our hosts' queues, and our travellers are offered a partner stop when no Azeroth
Taxi warlock serves it.

## Tested

In our two-client simulator (the same harness we test every Azeroth Taxi release with):

- a Voidtaxi-style rider sees an Azeroth Taxi warlock at Orgrimmar, asks, and gets the invite;
- an Azeroth Taxi traveller finds no host at Scarlet Monastery, is offered the Voidtaxi stop (3g), asks,
  and gets "you are #1 in line";
- a provider on another ruleset (realm id 94) never shows up on a realm-93 board.

## Open points to agree on

1. Stop matching: positions only, or a shared list of stop ids for the main stops.
2. Price floor per kind of ride (summon, portal), and whether a stop under the floor is shown at all.
3. Who is offered first: we suggest each addon offers its own providers first and partners as overflow.
4. Version handshake for later changes (`TL2`).
