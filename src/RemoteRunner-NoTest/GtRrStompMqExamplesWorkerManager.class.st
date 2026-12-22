Class {
	#name : #GtRrStompMqExamplesWorkerManager,
	#superclass : #GtRrWorkerManager,
	#category : #'RemoteRunner-NoTest'
}

{ #category : #private }
GtRrStompMqExamplesWorkerManager >> newWorkerLocalProcessArgumentsFor: someSettings index: aString [
	^ (super newWorkerLocalProcessArgumentsFor: someSettings index: aString)
		addAll: {'--attribute'.
				GtRrWorker stompMqQueueNames.
				self remoteRunner server stompMqQueueNamesAttribute};
		yourself
]
