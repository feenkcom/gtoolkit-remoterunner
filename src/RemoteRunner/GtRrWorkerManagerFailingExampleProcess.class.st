"
I stand in for a worker OS process that can't be terminated, e.g. whose handle went stale after the image was resumed: {{gtMethod:GtRrWorkerManagerFailingExampleProcess>>terminate}} signals an error. See {{gtMethod:GtRrWorkerManagerExamples>>cleanupErrorIsReportedOutsideSharedAccess}}.
"
Class {
	#name : #GtRrWorkerManagerFailingExampleProcess,
	#superclass : #GtRrWorkerManagerExampleProcess,
	#instVars : [
		'terminateError'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #'api - process' }
GtRrWorkerManagerFailingExampleProcess >> terminate [
	"Fail to terminate: signal an error, kept as terminateError so that the examples can recognise it"

	terminateError := Error new
			messageText: 'The example process can''t be terminated';
			yourself.
	terminateError signal
]

{ #category : #accessing }
GtRrWorkerManagerFailingExampleProcess >> terminateError [
	"Answer the error signalled by the last #terminate, or nil"

	^ terminateError
]
