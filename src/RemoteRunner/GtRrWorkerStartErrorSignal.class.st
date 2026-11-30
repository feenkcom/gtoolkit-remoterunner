"
I am emitted when a {{gtClass:GtRrWorkerManager}} can't start a worker process, see {{gtMethod:GtRrWorkerManager>>startWorkerProcessesIndexed:into:}}.
The worker counts as a failure.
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
