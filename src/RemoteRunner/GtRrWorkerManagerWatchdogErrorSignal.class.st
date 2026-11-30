"
I am emitted when an error ends a watchdog pass of a {{gtClass:GtRrWorkerManager}}, see {{gtMethod:GtRrWorkerManager>>runWatchdogPassFor:}}.
The error unwinds the pass, so the runner's sharedAccess is released, and the watchdog carries on with its next pass.
"
Class {
	#name : #GtRrWorkerManagerWatchdogErrorSignal,
	#superclass : #GtRrWorkerManagerErrorSignal,
	#category : #'RemoteRunner-Signals'
}

{ #category : #accessing }
GtRrWorkerManagerWatchdogErrorSignal >> signalTypeLabel [
	^ 'Worker manager watchdog error'
]
