"
I am emitted when a {{gtClass:GtRrWorkerManager}} can't start a worker process, see {{gtMethod:GtRrWorkerManager>>startWorkersReserved:run:}}.
The worker counts as a failure if the watchdog run that tried to start it is still the current one, see {{gtMethod:GtRrWorkerManager>>watchDogCheckFor:}}: once the worker manager was shut down or started again, it doesn't.
"
Class {
	#name : #GtRrWorkerStartErrorSignal,
	#superclass : #GtRrWorkerManagerErrorSignal,
	#category : #'RemoteRunner-Signals'
}

{ #category : #accessing }
GtRrWorkerStartErrorSignal >> signalTypeLabel [
	^ 'Worker start error'
]
