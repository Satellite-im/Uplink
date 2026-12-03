/// Notes to self (GMFB-88, @fluffyvee, Android 0.13.1: "On other platforms people would use either the dms of a alt
/// account or create the platform equivalent of a circle to store notes"): a conversation with yourself at the top of
/// Messages, where words, links, pictures and files are dropped as in any chat. It is kept as a conversation with a
/// friend by username is (lib/standalone/chats.dart), under an address no username can have, and what is written in it
/// goes to nobody: it is kept here and copied to the account's other devices, as every such conversation is
/// (lib/friends/friends.dart, GMFB-21), so it is on all of them, and on a new one with the rest of the history.
library;

/// The conversation's address: a username's shape ("@" and the name) with a character no username may have
/// (lib/me/me.dart), so it is never someone's.
const notesAddress = '@:notes';

/// Whether [address] is the notes' own.
bool isNotes(String address) => address == notesAddress;
