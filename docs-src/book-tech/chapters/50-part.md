# Part Five: Building on Uplink: the SDK

Everything so far has been about Uplink the app. This part is about Uplink as a platform: the software development kit that lets another program speak in an Uplink space exactly as the app does. A bot that greets newcomers, a server that posts each trade as it happens, a web page with a community's chat in one tag, a dashboard for whoever runs it.

The SDK is not a gateway or a hosted API. There is no Uplink server holding your messages for you to fetch. Each library carries the protocol itself: it makes keys, signs in to a relay, derives a space's room and key from its link, seals and opens every message on the machine it runs on, and checks every roster it hears. The relay carries bytes it cannot read, for an SDK program as for a phone.

The chapters go from the layers and the identity model, through spaces, rosters and the chat, to the web component, cards in messages and the dashboard, and end with worked examples, how the libraries are held to one another, and what is still to come.
