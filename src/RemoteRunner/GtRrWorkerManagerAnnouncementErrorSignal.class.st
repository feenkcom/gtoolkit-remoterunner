"
I am emitted when an error is signalled while a {{gtClass:GtRrWorkerManager}} makes one of its deferred announcements, see {{gtMethod:GtRrWorkerManager>>announcePending}}.
The error ends that announcement only: the worker manager carries on with the others.
"
Class {
	#name : #GtRrWorkerManagerAnnouncementErrorSignal,
	#superclass : #GtRrWorkerManagerErrorSignal,
	#category : #'RemoteRunner-Signals'
}

{ #category : #accessing }
GtRrWorkerManagerAnnouncementErrorSignal >> signalTypeLabel [
	"Answer the label of the receiver's type of signal"

	^ 'Worker manager announcement error'
]
