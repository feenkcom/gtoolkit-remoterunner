"
I stand in for a pending promise whose {{gtMethod:GtRrProcessRegistryFailingPromise>>#cancelHard}} signals an error, see {{gtMethod:GtRrProcessRegistryExamples>>#errorOnOneEntryDoesNotStopTheOthers}}.
"
Class {
	#name : #GtRrProcessRegistryFailingPromise,
	#superclass : #Object,
	#category : #'RemoteRunner-Examples'
}

{ #category : #actions }
GtRrProcessRegistryFailingPromise >> cancelHard [
	self error: 'Cancelling fails on purpose'
]

{ #category : #testing }
GtRrProcessRegistryFailingPromise >> isSettled [
	^false
]
