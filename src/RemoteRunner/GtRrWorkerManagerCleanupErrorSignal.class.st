"
I am emitted when an error is signalled while a {{gtClass:GtRrWorkerManager}} cleans up after a watchdog pass, e.g. terminating a worker process whose handle went stale after the image was resumed, see {{gtMethod:GtRrWorkerManager>>cleanUp:}}.
The cleanup often runs during unwinding, within the runner's sharedAccess, where an unhandled error would open a debugger while sharedAccess is owned: the worker manager handles the error and carries on.
"
Class {
	#name : #GtRrWorkerManagerCleanupErrorSignal,
	#superclass : #GtRrWorkerManagerErrorSignal,
	#category : #'RemoteRunner-Signals'
}

{ #category : #accessing }
GtRrWorkerManagerCleanupErrorSignal >> signalTypeLabel [
	"Answer the label of the receiver's type of signal"

	^ 'Worker manager cleanup error'
]
