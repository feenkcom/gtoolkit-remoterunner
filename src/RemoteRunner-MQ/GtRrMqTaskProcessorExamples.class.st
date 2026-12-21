"
I exemplify GtRrMqTaskProcessor, using a GtRrExamplesMqTaskProcessorStub instead of an MQ server.
"
Class {
	#name : #GtRrMqTaskProcessorExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-MQ'
}

{ #category : #examples }
GtRrMqTaskProcessorExamples >> cancelledTaskIsNotReported [
	"Cancelling the promise of a running task, as the registry does at image resume, is not an error: the task callback doesn't fork a process reporting it"
	<gtExample>
	<return: #GtRrExamplesMqTaskProcessorStub>
	| stub before promise handled received |
	stub := GtRrExamplesMqTaskProcessorStub new.
	GtRrMqTaskProcessor new gtRrMqProcessor: stub.
	before := GtRrProcessRegistry promises asIdentitySet.
	handled := Semaphore new.
	
	[stub taskCallback value: stub value: nil value: nil.
	promise := (GtRrProcessRegistry promises
				reject: [:each | before includes: each]) first.
	self assert: stub writes asArray equals: #(#ack).
	self assert: stub waitUntilStarted not.
	promise then: [:value | handled signal]
		otherwise: 
			[:anError |
			received := anError.
			handled signal].
	promise cancelHard.
	self deny: (handled waitTimeoutMilliseconds: 5000).
	self assert: promise isCancelled.
	self assert: (AsyncFutureCancelled handles: received).
	self assert: self liveErrorReporters isEmpty]
			ensure: 
				[stub releaseTask.
				promise ifNotNil: [promise cancelHard].
				self liveErrorReporters do: [:each | each terminate]].
	^stub
]

{ #category : #private }
GtRrMqTaskProcessorExamples >> liveErrorReporters [
	^GtRrProcessRegistry processes select: 
			[:each |
			each isTerminated not
				and: [each name = 'GtRrMqTaskProcessor task callback error']]
]
