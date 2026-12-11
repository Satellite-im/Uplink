# Part Four: The relays

Every message in Uplink is sealed on the device that writes it, so a relay is never trusted with what people say. It is trusted with something smaller and still important: being there. It holds packets for people who are away, keeps a month of a circle's history, wakes a closed iPhone, and passes sealed packets to other relays.

This part is about that server. It starts with the program itself: one small process, its services, how a connection signs in, and exactly what it keeps and for how long. Then rooms, the shared places circles, spaces and calls are built on, and the backlog kept for people who are away. Then the network: how relays prove who they are to each other, what crosses between them, and how Uplink's twenty official relays on six continents work as one. Last, running a relay yourself, and the limits that keep a server open to anyone from being worn down by anyone.

How a packet moves on the wire is Part Three's subject. How sealing works is Part Two's.
